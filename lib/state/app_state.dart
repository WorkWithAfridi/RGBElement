import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:material_ui/material_ui.dart' show Color, HSVColor;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/light_scene.dart';
import '../models/saved_light.dart';
import '../protocol/leddmx_protocol.dart';
import '../protocol/light_drivers.dart';

enum LinkStatus { disconnected, connecting, connected }

/// Live connection to one saved light.
class LightLink {
  LightLink(this.saved);

  final SavedLight saved;
  LinkStatus status = LinkStatus.disconnected;
  BluetoothDevice? device;
  BluetoothCharacteristic? _write;
  LightDriver? driver;
  StreamSubscription<BluetoothConnectionState>? _connectionSub;
  StreamSubscription<List<int>>? _notifySub;
  Future<void> _writeChain = Future.value();
  Timer? _retry;
  int _retries = 0;
  bool manualDisconnect = false;
  bool isOn = false;
  int? rssi;
  String? error;

  String get id => saved.id;
  String get name => saved.name;
  bool get isConnected =>
      status == LinkStatus.connected && _write != null && driver != null;
  bool get isConnecting => status == LinkStatus.connecting;

  /// Family to show for this light, even while disconnected.
  LightFamily get family =>
      driver?.family ??
      saved.override ??
      saved.lastFamily ??
      guessFamily(saved.name);
}

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState() {
    WidgetsBinding.instance.addObserver(this);
    _scanSubscription = FlutterBluePlus.onScanResults.listen(_onScanResults);
    _scanningSubscription = FlutterBluePlus.isScanning.listen((scanning) {
      isScanning = scanning;
      notifyListeners();
    });
  }

  /// Android keeps roughly seven concurrent GATT links; stay below that.
  static const maxLights = 6;

  final Map<String, ScanResult> _results = {};
  final Map<String, LightLink> _links = {};
  final List<LightScene> scenes = [];
  final List<int> favorites = [];
  final List<String> activity = [];
  final ValueNotifier<bool> darkMode = ValueNotifier(true);
  final ValueNotifier<int> tabSelection = ValueNotifier(0);
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<bool>? _scanningSubscription;
  Future<void> _connectQueue = Future.value();
  Timer? _colorDebounce;
  Timer? _brightnessDebounce;
  Timer? _speedDebounce;
  Timer? _temperatureDebounce;
  Timer? _persistenceDebounce;
  Timer? _sleepTimer;
  ProtocolOptions options = const ProtocolOptions();
  int selectedTab = 0;
  int selectedColor = 0xff73e5b0;
  int brightness = 78;
  int speed = 48;
  int temperature = 50;
  int pattern = 0;
  bool isOn = false;
  bool isMicOn = false;
  bool isScanning = false;
  bool isDark = true;
  bool onboardingComplete = false;
  bool showAllDevices = false;
  String? errorMessage;
  int? sleepMinutes;
  bool _restoreInProgress = false;

  // ---------------------------------------------------------------------
  // Derived state
  // ---------------------------------------------------------------------

  List<LightLink> get lights => _links.values.toList();
  LightLink? light(String id) => _links[id];
  bool get hasSavedLights => _links.isNotEmpty;

  /// Connected lights that controls apply to.
  List<LightLink> get targets =>
      _links.values.where((l) => l.isConnected && l.saved.included).toList();

  int get connectedCount => _links.values.where((l) => l.isConnected).length;
  bool get isConnected => targets.isNotEmpty;
  bool get isConnecting => _links.values.any((l) => l.isConnecting);
  bool isConnectingTo(String id) => _links[id]?.isConnecting ?? false;

  /// Headline for the Control tab.
  String? get deviceName {
    final t = targets;
    if (t.length == 1) return t.first.name;
    if (t.length > 1) return '${t.length} lights';
    if (_links.length == 1) return _links.values.first.name;
    if (_links.length > 1) return '${_links.length} saved lights';
    return null;
  }

  int? get rssi {
    final t = targets;
    return t.length == 1 ? t.first.rssi : null;
  }

  String get connectionLabel {
    final n = connectedCount;
    if (n > 1) return '$n connected';
    if (n == 1) return 'Connected';
    return isConnecting ? 'Connecting' : 'Not connected';
  }

  /// Driver whose effect catalog the Effects tab shows.
  LightDriver get activeDriver {
    final t = targets;
    if (t.isNotEmpty) return t.first.driver!;
    final family = _links.isEmpty
        ? LightFamily.leddmx
        : _links.values.first.family;
    return _driverFor(family, _links.isEmpty ? '' : _links.values.first.name);
  }

  LightFamily get activeFamily => activeDriver.family;
  List<EffectEntry> get effects => activeDriver.effects;
  EffectEntry get currentEffect =>
      effects[pattern.clamp(0, effects.length - 1)];

  /// Number of included lights that a family-specific control reaches.
  int targetsOf(LightFamily family) =>
      targets.where((l) => l.driver!.family == family).length;

  bool get supportsTemperature =>
      targets.isEmpty || targets.any((l) => l.driver!.supportsTemperature);
  bool get supportsMic =>
      targets.isEmpty || targets.any((l) => l.driver!.supportsMic);

  List<ScanResult> get devices =>
      _results.values
          .where((r) => !_links.containsKey(r.device.remoteId.str))
          .toList()
        ..sort((a, b) => b.rssi.compareTo(a.rssi));

  LightDriver _driverFor(LightFamily family, String name) => resolveDriver(
    name: name,
    characteristics: const {},
    leddmxOptions: options,
    override: family,
  );

  void selectTab(int index) {
    selectedTab = index;
    tabSelection.value = index;
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    scenes
      ..clear()
      ..addAll(LightScene.decodeAll(prefs.getString('rgbelement.scenes')));
    favorites
      ..clear()
      ..addAll(
        (prefs.getStringList('rgbelement.favorites') ?? []).map(
          (v) => int.tryParse(v) ?? 0,
        ),
      );
    activity
      ..clear()
      ..addAll(prefs.getStringList('rgbelement.activity') ?? []);
    isDark = prefs.getBool('rgbelement.dark') ?? true;
    darkMode.value = isDark;
    selectedColor =
        0xff000000 |
        (prefs.getInt('rgbelement.color') ?? (selectedColor & 0xffffff));
    brightness = prefs.getInt('rgbelement.brightness') ?? brightness;
    speed = prefs.getInt('rgbelement.speed') ?? speed;
    showAllDevices = prefs.getBool('rgbelement.showAllDevices') ?? false;
    options = ProtocolOptions(
      framePad: prefs.getInt('rgbelement.framePad') ?? 0xff,
      colorDataByte7: prefs.getInt('rgbelement.colorByte7') ?? 0,
      powerOn: prefs.getInt('rgbelement.powerOn') ?? 1,
      powerOff: prefs.getInt('rgbelement.powerOff') ?? 0,
    );
    _links.clear();
    for (final saved in SavedLight.decodeAll(
      prefs.getString('rgbelement.lights'),
    )) {
      _links[saved.id] = LightLink(saved);
    }
    // Migrate the single saved light from versions before multi-light.
    final legacyId = prefs.getString('rgbelement.lastDeviceId');
    if (legacyId != null && !_links.containsKey(legacyId)) {
      _links[legacyId] = LightLink(
        SavedLight(
          id: legacyId,
          name: prefs.getString('rgbelement.lastDeviceName') ?? 'RGB light',
          lastFamily: LightFamily.leddmx,
        ),
      );
    }
    onboardingComplete =
        prefs.getBool('rgbelement.onboardingComplete') ?? _links.isNotEmpty;
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    if (onboardingComplete) return;
    onboardingComplete = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('rgbelement.onboardingComplete', true);
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('rgbelement.scenes', LightScene.encodeAll(scenes));
    await prefs.setStringList(
      'rgbelement.favorites',
      favorites.map((e) => e.toString()).toList(),
    );
    await prefs.setStringList(
      'rgbelement.activity',
      activity.take(30).toList(),
    );
    await prefs.setBool('rgbelement.dark', isDark);
    await prefs.setBool('rgbelement.showAllDevices', showAllDevices);
    await prefs.setInt('rgbelement.color', selectedColor & 0xffffff);
    await prefs.setInt('rgbelement.brightness', brightness);
    await prefs.setInt('rgbelement.speed', speed);
    await prefs.setInt('rgbelement.framePad', options.framePad);
    await prefs.setInt('rgbelement.colorByte7', options.colorDataByte7);
    await prefs.setInt('rgbelement.powerOn', options.powerOn);
    await prefs.setInt('rgbelement.powerOff', options.powerOff);
    await prefs.setString(
      'rgbelement.lights',
      SavedLight.encodeAll(_links.values.map((l) => l.saved)),
    );
    await prefs.remove('rgbelement.lastDeviceId');
    await prefs.remove('rgbelement.lastDeviceName');
  }

  void _scheduleSave() {
    _persistenceDebounce?.cancel();
    _persistenceDebounce = Timer(const Duration(milliseconds: 350), () {
      unawaited(_save());
    });
  }

  // ---------------------------------------------------------------------
  // Discovery
  // ---------------------------------------------------------------------

  Future<bool> _ensurePermissions({required bool scanning}) async {
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    final sdkInt = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
    final permissions = sdkInt < 31
        ? [Permission.locationWhenInUse]
        : [if (scanning) Permission.bluetoothScan, Permission.bluetoothConnect];
    final statuses = await permissions.request();
    return statuses.values.every((s) => s.isGranted);
  }

  Future<void> scan() async {
    errorMessage = null;
    try {
      if (!await _ensurePermissions(scanning: true)) {
        errorMessage = 'Bluetooth permission is needed to find your lights.';
        notifyListeners();
        return;
      }
      if (FlutterBluePlus.adapterStateNow == BluetoothAdapterState.off) {
        errorMessage = 'Bluetooth is off. Turn it on to find your lights.';
        notifyListeners();
        return;
      }
      var needsLocation = false;
      if (defaultTargetPlatform == TargetPlatform.android) {
        needsLocation =
            (await DeviceInfoPlugin().androidInfo).version.sdkInt < 31;
      }
      _results.clear();
      isScanning = true;
      notifyListeners();
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 12),
        continuousUpdates: true,
        androidUsesFineLocation: needsLocation,
      );
    } catch (error) {
      errorMessage = _friendlyError(error);
      isScanning = false;
      notifyListeners();
    }
  }

  static String nameOf(ScanResult r) => r.device.platformName.isNotEmpty
      ? r.device.platformName
      : r.advertisementData.advName;

  void _onScanResults(List<ScanResult> results) {
    isScanning = FlutterBluePlus.isScanningNow;
    for (final result in results) {
      final name = nameOf(result);
      final id = result.device.remoteId.str;
      final known = _links[id];
      if (known != null) {
        known.rssi = result.rssi;
        continue;
      }
      final services = result.advertisementData.serviceUuids.map(
        (u) => u.str128,
      );
      if (showAllDevices
          ? name.isNotEmpty
          : (name.isNotEmpty && looksLikeLight(name, services))) {
        _results[id] = result;
      }
    }
    notifyListeners();
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    isScanning = false;
    notifyListeners();
  }

  Future<void> setShowAllDevices(bool value) async {
    showAllDevices = value;
    notifyListeners();
    await _save();
    if (isScanning) {
      await stopScan();
      await scan();
    }
  }

  // ---------------------------------------------------------------------
  // Connections
  // ---------------------------------------------------------------------

  LightLink _ensureLink(String id, String name) => _links.putIfAbsent(
    id,
    () =>
        LightLink(SavedLight(id: id, name: name.isEmpty ? 'RGB light' : name)),
  );

  /// Connects to [device] without touching other connected lights.
  Future<void> connect(BluetoothDevice device, {bool restoring = false}) {
    final id = device.remoteId.str;
    final existing = _links[id];
    if (existing == null && _links.length >= maxLights) {
      errorMessage =
          'RGB Element can keep up to $maxLights lights. Forget one to add another.';
      notifyListeners();
      return Future.value();
    }
    final result = _results[id];
    final link = _ensureLink(
      id,
      device.platformName.isNotEmpty
          ? device.platformName
          : result != null
          ? nameOf(result)
          : '',
    );
    if (link.status != LinkStatus.disconnected) return Future.value();
    link
      ..status = LinkStatus.connecting
      ..manualDisconnect = false
      ..error = null
      ..rssi = result?.rssi ?? link.rssi;
    errorMessage = null;
    _results.remove(id);
    notifyListeners();
    final run = _connectQueue.then(
      (_) => _connectNow(link, device, restoring: restoring),
    );
    _connectQueue = run.catchError((_) {});
    return run;
  }

  Future<void> _connectNow(
    LightLink link,
    BluetoothDevice device, {
    required bool restoring,
  }) async {
    if (link.manualDisconnect || !_links.containsKey(link.id)) {
      link.status = LinkStatus.disconnected;
      notifyListeners();
      return;
    }
    try {
      if (!await _ensurePermissions(scanning: false)) {
        throw Exception('Bluetooth permission is needed to connect.');
      }
      if (isScanning) await stopScan();
      link.device = device;
      await device.connect(
        timeout: const Duration(seconds: 15),
        license: License.nonprofit,
      );
      await link._connectionSub?.cancel();
      link._connectionSub = device.connectionState.listen(
        (state) => _onConnectionState(link, state),
      );
      late Map<String, BluetoothCharacteristic> characteristics;
      late LightDriver driver;
      BluetoothCharacteristic? write;
      // Android can hand back a stale or partial service list (often after a
      // reinstall or a firmware change). If the control channel is missing,
      // clear the cached GATT table once and discover again.
      for (var attempt = 0; attempt < 2 && write == null; attempt++) {
        if (attempt > 0) {
          if (defaultTargetPlatform == TargetPlatform.android) {
            try {
              await device.clearGattCache();
            } catch (_) {}
          }
          await Future<void>.delayed(const Duration(milliseconds: 600));
        }
        final services = await device.discoverServices(timeout: 15);
        characteristics = {
          for (final s in services)
            for (final c in s.characteristics) c.uuid.str128.toLowerCase(): c,
        };
        driver = resolveDriver(
          name: link.name,
          characteristics: characteristics.keys.toSet(),
          leddmxOptions: options,
          override: link.saved.override,
        );
        write = driver.writeCharacteristics
            .map((u) => characteristics[u])
            .whereType<BluetoothCharacteristic>()
            .where(
              (c) => c.properties.write || c.properties.writeWithoutResponse,
            )
            .firstOrNull;
      }
      if (write == null) {
        throw Exception(
          'No ${driver.label} control channel found. Try another protocol in the light’s settings.',
        );
      }
      link
        .._write = write
        ..driver = driver
        .._retries = 0
        ..status = LinkStatus.connected
        ..saved.lastFamily = driver.family;
      await _subscribeNotifications(link, characteristics);
      for (final frame in driver.handshake) {
        await _writeFrame(link, frame);
        await Future<void>.delayed(driver.handshakeGap);
      }
      link.isOn = true;
      isOn = true;
      _sendTo(link, driver.power(true));
      final request = driver.statusRequest;
      if (request != null) _sendTo(link, [request]);
      unawaited(_save());
      _record('Connected to ${link.name} · ${driver.label}');
    } catch (error) {
      link
        ..status = LinkStatus.disconnected
        .._write = null
        ..error = _friendlyError(error);
      errorMessage = '${link.name}: ${link.error}';
      if (!restoring) _record('Couldn’t connect to ${link.name}');
      await link._connectionSub?.cancel();
      link._connectionSub = null;
      try {
        await device.disconnect();
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _subscribeNotifications(
    LightLink link,
    Map<String, BluetoothCharacteristic> characteristics,
  ) async {
    final driver = link.driver!;
    final notify = driver.notifyCharacteristics
        .map((u) => characteristics[u])
        .whereType<BluetoothCharacteristic>()
        .where((c) => c.properties.notify)
        .firstOrNull;
    if (notify == null) return;
    try {
      await notify.setNotifyValue(true);
      await link._notifySub?.cancel();
      link._notifySub = notify.onValueReceived.listen((data) {
        final readback = link.driver?.parseStatus(data);
        if (readback == null) return;
        if (readback.isOn != null) link.isOn = readback.isOn!;
        // With a single light, reflect its real state in the controls.
        if (targets.length == 1 && targets.first == link) {
          if (readback.isOn != null) isOn = readback.isOn!;
          if (readback.color != null) {
            selectedColor = 0xff000000 | readback.color!;
          }
        }
        notifyListeners();
      });
    } catch (_) {
      // Readback is a bonus; control still works without it.
    }
  }

  void _onConnectionState(LightLink link, BluetoothConnectionState state) {
    if (state != BluetoothConnectionState.disconnected) return;
    final wasConnected = link.status == LinkStatus.connected;
    link
      ..status = LinkStatus.disconnected
      .._write = null;
    link._notifySub?.cancel();
    link._notifySub = null;
    if (wasConnected && !link.manualDisconnect) {
      _record('${link.name} disconnected');
      if (link._retries < 2) {
        link._retries++;
        link._retry?.cancel();
        link._retry = Timer(Duration(seconds: 3 * link._retries), () {
          if (link.status == LinkStatus.disconnected &&
              !link.manualDisconnect) {
            unawaited(
              connect(BluetoothDevice.fromId(link.id), restoring: true),
            );
          }
        });
      }
    }
    notifyListeners();
  }

  Future<void> disconnectLight(LightLink link) async {
    link
      ..manualDisconnect = true
      ..status = LinkStatus.disconnected
      .._write = null;
    link._retry?.cancel();
    await link._notifySub?.cancel();
    link._notifySub = null;
    await link._connectionSub?.cancel();
    link._connectionSub = null;
    final device = link.device ?? BluetoothDevice.fromId(link.id);
    try {
      await device.disconnect();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> reconnectLight(LightLink link) async {
    link.manualDisconnect = false;
    link._retries = 0;
    await connect(BluetoothDevice.fromId(link.id));
  }

  Future<void> forgetLight(LightLink link) async {
    await disconnectLight(link);
    _links.remove(link.id);
    _record('Forgot ${link.name}');
    await _save();
    notifyListeners();
  }

  void renameLight(LightLink link, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    link.saved.name = trimmed;
    _scheduleSave();
    notifyListeners();
  }

  void setIncluded(LightLink link, bool included) {
    link.saved.included = included;
    _clampPattern();
    _scheduleSave();
    notifyListeners();
  }

  /// Forces a protocol for [link] (`null` = automatic) and reconnects.
  Future<void> setProtocolOverride(LightLink link, LightFamily? family) async {
    link.saved.override = family;
    await _save();
    notifyListeners();
    if (link.status != LinkStatus.disconnected) {
      await disconnectLight(link);
      await reconnectLight(link);
    }
  }

  /// Blinks one light so the user can tell which one it is.
  Future<void> identify(LightLink link) async {
    final driver = link.driver;
    if (!link.isConnected || driver == null) return;
    for (var i = 0; i < 2; i++) {
      _sendTo(link, driver.power(false));
      await Future<void>.delayed(const Duration(milliseconds: 380));
      _sendTo(link, driver.power(true));
      await Future<void>.delayed(const Duration(milliseconds: 380));
    }
    link.isOn = true;
    notifyListeners();
  }

  Future<void> reconnectSaved() async {
    if (_restoreInProgress) return;
    _restoreInProgress = true;
    try {
      final pending = _links.values
          .where(
            (l) => l.status == LinkStatus.disconnected && !l.manualDisconnect,
          )
          .toList();
      await Future.wait(
        pending.map(
          (l) => connect(BluetoothDevice.fromId(l.id), restoring: true),
        ),
      );
    } finally {
      _restoreInProgress = false;
    }
  }

  Future<void> restoreSavedDeviceOnStartup() => reconnectSaved();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(reconnectSaved());
  }

  // ---------------------------------------------------------------------
  // Sending
  // ---------------------------------------------------------------------

  Future<void> _writeFrame(LightLink link, List<int> frame) async {
    final c = link._write;
    if (c == null) return;
    await c.write(frame, withoutResponse: c.properties.writeWithoutResponse);
  }

  /// Queues [frames] for one light; frames to a light never interleave.
  void _sendTo(LightLink link, Frames frames) {
    if (frames.isEmpty) return;
    final gap = link.driver?.frameGap ?? Duration.zero;
    link._writeChain = link._writeChain.then((_) async {
      for (final frame in frames) {
        if (!link.isConnected) return;
        try {
          await _writeFrame(link, frame);
        } catch (error) {
          link.error = _friendlyError(error);
          errorMessage = '${link.name}: ${link.error}';
          notifyListeners();
          return;
        }
        if (frames.length > 1) await Future<void>.delayed(gap);
      }
    });
  }

  /// Sends to every included, connected light. [only] limits the command to
  /// one family (effects and speed are family-specific).
  bool _broadcast(
    Frames Function(LightDriver driver) build, {
    LightFamily? only,
  }) {
    final t = targets;
    if (t.isEmpty) {
      errorMessage = _links.isEmpty
          ? 'Connect a light to send controls.'
          : 'No connected light is included in controls.';
      notifyListeners();
      return false;
    }
    for (final link in t) {
      final driver = link.driver!;
      if (only != null && driver.family != only) continue;
      _sendTo(link, build(driver));
    }
    return true;
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Controls
  // ---------------------------------------------------------------------

  void setPower(bool on) {
    isOn = on;
    for (final link in targets) {
      link.isOn = on;
    }
    notifyListeners();
    if (_broadcast((d) => d.power(on))) {
      _record(on ? 'Lights turned on' : 'Lights turned off');
    }
  }

  void setLightPower(LightLink link, bool on) {
    final driver = link.driver;
    if (!link.isConnected || driver == null) return;
    link.isOn = on;
    _sendTo(link, driver.power(on));
    notifyListeners();
  }

  void setColor(int color, {bool debounce = true}) {
    selectedColor = color | 0xff000000;
    pattern = 0;
    _scheduleSave();
    notifyListeners();
    _colorDebounce?.cancel();
    if (!debounce) {
      _sendColor();
    } else {
      _colorDebounce = Timer(const Duration(milliseconds: 65), _sendColor);
    }
  }

  void setHue(double hue) {
    final current = HSVColor.fromColor(Color(selectedColor));
    setColor(current.withHue(hue).toColor().toARGB32());
  }

  void setColorRichness(int value) {
    final current = HSVColor.fromColor(Color(selectedColor));
    setColor(
      current.withSaturation(value.clamp(0, 100) / 100).toColor().toARGB32(),
    );
  }

  void _sendColor() {
    final rgb = selectedColor & 0xffffff;
    _broadcast((d) => d.color(rgb, brightness: brightness));
  }

  void setBrightness(int value) {
    brightness = value.clamp(0, 100);
    notifyListeners();
    _brightnessDebounce?.cancel();
    _brightnessDebounce = Timer(const Duration(milliseconds: 70), () {
      final rgb = selectedColor & 0xffffff;
      _broadcast((d) => d.brightness(brightness, rgb: rgb));
    });
    _scheduleSave();
  }

  void setSpeed(int value) {
    speed = value.clamp(0, 100);
    notifyListeners();
    _speedDebounce?.cancel();
    _speedDebounce = Timer(const Duration(milliseconds: 90), () {
      final current = currentEffect;
      _broadcast((d) => d.speed(speed, current: current), only: activeFamily);
    });
    _scheduleSave();
  }

  void setTemperature(int value) {
    temperature = value.clamp(0, 100);
    notifyListeners();
    _temperatureDebounce?.cancel();
    _temperatureDebounce = Timer(const Duration(milliseconds: 70), () {
      _broadcast((d) => d.temperature(temperature));
    });
  }

  void setPattern(int index) {
    pattern = index.clamp(0, effects.length - 1);
    notifyListeners();
    final entry = currentEffect;
    final rgb = selectedColor & 0xffffff;
    _broadcast(
      (d) => d.effect(entry, speed: speed, rgb: rgb, brightness: brightness),
      only: activeFamily,
    );
  }

  void _clampPattern() {
    if (pattern >= effects.length) pattern = 0;
  }

  void setMic(bool enabled) {
    isMicOn = enabled;
    notifyListeners();
    _broadcast((d) => d.mic(enabled));
  }

  bool hasFavorite(int color) => favorites.contains(color & 0xffffff);

  void toggleFavorite([int? color]) {
    final value = (color ?? selectedColor) & 0xffffff;
    if (favorites.contains(value)) {
      favorites.remove(value);
    } else {
      favorites.insert(0, value);
      if (favorites.length > 24) favorites.removeLast();
    }
    _save();
    notifyListeners();
  }

  void saveScene(String name) {
    scenes.add(
      LightScene(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: name,
        color: selectedColor,
        brightness: brightness,
        speed: speed,
        pattern: pattern,
        temperature: temperature,
        family: activeFamily.name,
      ),
    );
    _save();
    _record('Saved look “$name”');
  }

  Future<void> applyScene(LightScene scene) async {
    selectedColor = scene.color;
    brightness = scene.brightness;
    speed = scene.speed;
    temperature = scene.temperature;
    isOn = true;
    final sceneFamily = LightFamily.byName(scene.family) ?? LightFamily.leddmx;
    pattern = sceneFamily == activeFamily
        ? scene.pattern.clamp(0, effects.length - 1)
        : 0;
    notifyListeners();
    final rgb = selectedColor & 0xffffff;
    _broadcast((d) {
      final effectList = d.effects;
      final useEffect =
          d.family == sceneFamily &&
          scene.pattern > 0 &&
          scene.pattern < effectList.length;
      return [
        ...d.power(true),
        if (d.supportsTemperature) ...d.temperature(temperature),
        ...d.color(rgb, brightness: brightness),
        ...d.brightness(brightness, rgb: rgb),
        if (useEffect)
          ...d.effect(
            effectList[scene.pattern],
            speed: speed,
            rgb: rgb,
            brightness: brightness,
          ),
      ];
    });
    for (final link in targets) {
      link.isOn = true;
    }
    _save();
  }

  void removeScene(LightScene scene) {
    scenes.removeWhere((item) => item.id == scene.id);
    _save();
    notifyListeners();
  }

  void setSleepTimer(int? minutes) {
    _sleepTimer?.cancel();
    sleepMinutes = minutes;
    if (minutes != null) {
      _sleepTimer = Timer(Duration(minutes: minutes), () {
        setPower(false);
        sleepMinutes = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<void> setDark(bool value) async {
    isDark = value;
    darkMode.value = value;
    notifyListeners();
    await _save();
  }

  /// LEDDMX firmware options; rebuilds drivers of connected LEDDMX lights.
  void updateOptions(ProtocolOptions value) {
    options = value;
    for (final link in _links.values) {
      if (link.driver?.family == LightFamily.leddmx) {
        link.driver = LeddmxDriver(options);
      }
    }
    _save();
    notifyListeners();
  }

  Future<void> demo() async {
    if (!isConnected) {
      errorMessage = 'Connect a light to start the color tour.';
      notifyListeners();
      return;
    }
    setPower(true);
    for (final color in [
      0xffff5370,
      0xffffc857,
      0xff73e5b0,
      0xff7c8cff,
      0xffca8cff,
    ]) {
      if (!isConnected) return;
      selectedColor = color;
      notifyListeners();
      _sendColor();
      await Future<void>.delayed(const Duration(milliseconds: 850));
    }
  }

  void _record(String message) {
    final time = DateTime.now();
    activity.insert(
      0,
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}  $message',
    );
    if (activity.length > 30) activity.removeLast();
    _scheduleSave();
    notifyListeners();
  }

  String _friendlyError(Object error) {
    final message = error.toString();
    if (message.contains('timeout') || message.contains('Timeout')) {
      return 'The light took too long to respond. Power-cycle it and try again.';
    }
    if (message.contains('permission') || message.contains('Permission')) {
      return 'Bluetooth permission is required to use nearby lights.';
    }
    if (message.contains('must be turned on') ||
        message.contains('adapter is off') ||
        message.contains('Bluetooth is off')) {
      return 'Bluetooth is off. Turn it on to find and control your lights.';
    }
    if (message.contains('133') || message.contains('GATT_ERROR')) {
      return 'The light refused the connection. Close other LED apps and try again.';
    }
    return message.replaceFirst('Exception: ', '');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scanSubscription?.cancel();
    _scanningSubscription?.cancel();
    for (final link in _links.values) {
      link._connectionSub?.cancel();
      link._notifySub?.cancel();
      link._retry?.cancel();
    }
    _colorDebounce?.cancel();
    _brightnessDebounce?.cancel();
    _speedDebounce?.cancel();
    _temperatureDebounce?.cancel();
    _persistenceDebounce?.cancel();
    _sleepTimer?.cancel();
    darkMode.dispose();
    tabSelection.dispose();
    super.dispose();
  }
}
