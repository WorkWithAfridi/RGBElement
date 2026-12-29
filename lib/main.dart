import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:material_ui/material_ui.dart';

import 'data/pattern_catalog.dart';
import 'models/light_scene.dart';
import 'protocol/light_drivers.dart';
import 'protocol/leddmx_protocol.dart';
import 'state/app_state.dart';
import 'theme/zora_theme.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  final state = AppState();
  final start = DateTime.now();
  await state.initialize();
  final elapsed = DateTime.now().difference(start);
  if (elapsed < const Duration(milliseconds: 550)) {
    await Future<void>.delayed(const Duration(milliseconds: 550) - elapsed);
  }
  runApp(RGBElementApp(state: state));
  WidgetsBinding.instance.addPostFrameCallback((_) {
    FlutterNativeSplash.remove();
    unawaited(state.restoreSavedDeviceOnStartup());
  });
}

/// Keep in sync with `version:` in pubspec.yaml.
const appVersion = '1.1.0';

class RGBElementApp extends StatelessWidget {
  const RGBElementApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: state.darkMode,
    builder: (context, dark, _) => MaterialApp(
      title: 'RGBElement',
      debugShowCheckedModeBanner: false,
      theme: ZoraTheme.light(),
      darkTheme: ZoraTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: _AppEntry(state: state),
    ),
  );
}

class _AppEntry extends StatefulWidget {
  const _AppEntry({required this.state});
  final AppState state;

  @override
  State<_AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<_AppEntry> {
  late bool _showOnboarding;

  @override
  void initState() {
    super.initState();
    _showOnboarding = !widget.state.onboardingComplete;
    widget.state.addListener(_onStateChanged);
  }

  void _onStateChanged() {
    final shouldShowOnboarding = !widget.state.onboardingComplete;
    if (mounted && shouldShowOnboarding != _showOnboarding) {
      setState(() => _showOnboarding = shouldShowOnboarding);
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_showOnboarding
      ? RGBElementHome(state: widget.state)
      : _DeviceOnboarding(state: widget.state);
}

class _DeviceOnboarding extends StatelessWidget {
  const _DeviceOnboarding({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: AnimatedBuilder(
        animation: state,
        builder: (context, _) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                _gutter,
                Space.s12,
                _gutter,
                Space.s32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: state.completeOnboarding,
                      child: const Text('Explore first'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const _BrandMark(size: 72, iconSize: 38),
                  const SizedBox(height: Space.s24),
                  Text(
                    'Let’s connect\nyour light.',
                    style: ZoraText.h1.copyWith(color: context.zora.text),
                  ),
                  const SizedBox(height: Space.s12),
                  Text(
                    'Pair once, then your device stays saved for next time.',
                    style: ZoraText.body.copyWith(
                      color: context.zora.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 25),
                  _OnboardingSteps(
                    foundDevice: state.devices.isNotEmpty,
                    connected: state.isConnected,
                  ),
                  const SizedBox(height: 22),
                  if (state.isConnected) ...[
                    Container(
                      padding: const EdgeInsets.all(Space.s16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Radii.card),
                        color: context.zora.positiveSoft,
                        border: Border.all(color: context.zora.borderStrong),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            color: context.zora.positiveText,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  state.deviceName ?? 'Your RGB light',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                const Text(
                                  'Connected and ready to control',
                                  style: TextStyle(fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton.icon(
                        onPressed: state.completeOnboarding,
                        icon: const Icon(Icons.arrow_forward_rounded),
                        label: const Text('Start controlling'),
                      ),
                    ),
                  ] else ...[
                    if (state.errorMessage != null) ...[
                      _ErrorBanner(message: state.errorMessage!),
                      const SizedBox(height: 12),
                    ],
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton.icon(
                        onPressed: state.isScanning
                            ? state.stopScan
                            : state.scan,
                        icon: state.isScanning
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.bluetooth_searching_rounded),
                        label: Text(
                          state.isScanning
                              ? 'Searching nearby…'
                              : state.devices.isEmpty
                              ? 'Find my light'
                              : 'Search again',
                        ),
                      ),
                    ),
                    if (state.devices.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'LIGHTS NEARBY',
                        style: ZoraText.label.copyWith(
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                          color: context.zora.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final result in state.devices)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _DeviceRow(
                            name: AppState.nameOf(result),
                            rssi: result.rssi,
                            connecting: state.isConnectingTo(
                              result.device.remoteId.str,
                            ),
                            connected: false,
                            onTap: () => state.connect(result.device),
                          ),
                        ),
                    ] else if (!state.isScanning) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          'Turn on your light and keep it close to your phone.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: context.zora.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _OnboardingSteps extends StatelessWidget {
  const _OnboardingSteps({required this.foundDevice, required this.connected});
  final bool foundDevice;
  final bool connected;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _OnboardingStep(number: '1', label: 'Find', active: foundDevice),
      Expanded(
        child: Divider(
          color: context.zora.borderSubtle,
          indent: 7,
          endIndent: 7,
        ),
      ),
      _OnboardingStep(number: '2', label: 'Connect', active: connected),
      Expanded(
        child: Divider(
          color: context.zora.borderSubtle,
          indent: 7,
          endIndent: 7,
        ),
      ),
      _OnboardingStep(number: '3', label: 'Control', active: connected),
    ],
  );
}

class _OnboardingStep extends StatelessWidget {
  const _OnboardingStep({
    required this.number,
    required this.label,
    required this.active,
  });
  final String number;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active ? context.zora.primary : context.zora.surface,
          border: Border.all(
            color: active ? context.zora.primary : context.zora.borderStrong,
          ),
        ),
        child: active
            ? Icon(Icons.check_rounded, size: 18, color: context.zora.onPrimary)
            : Text(
                number,
                style: ZoraText.label.copyWith(
                  color: context.zora.textSecondary,
                  fontFeatures: ZoraText.tabular,
                ),
              ),
      ),
      const SizedBox(height: 6),
      Text(
        label,
        style: ZoraText.label.copyWith(
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: active ? context.zora.text : context.zora.textSecondary,
        ),
      ),
    ],
  );
}

class RGBElementHome extends StatefulWidget {
  const RGBElementHome({super.key, required this.state});
  final AppState state;

  @override
  State<RGBElementHome> createState() => _RGBElementHomeState();
}

class _RGBElementHomeState extends State<RGBElementHome> {
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: widget.state.tabSelection,
    builder: (context, selectedTab, _) => Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: selectedTab,
          children: [
            _ObservedTab(
              state: widget.state,
              active: selectedTab == 0,
              builder: () => _HomeTab(state: widget.state),
            ),
            _ObservedTab(
              state: widget.state,
              active: selectedTab == 1,
              builder: () => _EffectsTab(state: widget.state),
            ),
            _ObservedTab(
              state: widget.state,
              active: selectedTab == 2,
              builder: () => _StudioTab(state: widget.state),
            ),
            _ObservedTab(
              state: widget.state,
              active: selectedTab == 3,
              builder: () => _DevicesTab(state: widget.state),
            ),
            _ObservedTab(
              state: widget.state,
              active: selectedTab == 4,
              builder: () => _SettingsTab(state: widget.state),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedTab,
        onDestinationSelected: widget.state.selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.wb_sunny_outlined),
            selectedIcon: Icon(Icons.wb_sunny_rounded),
            label: 'Control',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'Effects',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_rounded),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'Studio',
          ),
          NavigationDestination(
            icon: Icon(Icons.bluetooth_searching_rounded),
            selectedIcon: Icon(Icons.bluetooth_connected_rounded),
            label: 'Lights',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_rounded),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'Settings',
          ),
        ],
      ),
    ),
  );
}

class _ObservedTab extends StatefulWidget {
  const _ObservedTab({
    required this.state,
    required this.active,
    required this.builder,
  });

  final AppState state;
  final bool active;
  final Widget Function() builder;

  @override
  State<_ObservedTab> createState() => _ObservedTabState();
}

class _ObservedTabState extends State<_ObservedTab> {
  @override
  void initState() {
    super.initState();
    if (widget.active) widget.state.addListener(_onStateChanged);
  }

  @override
  void didUpdateWidget(covariant _ObservedTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state || oldWidget.active != widget.active) {
      oldWidget.state.removeListener(_onStateChanged);
      if (widget.active) widget.state.addListener(_onStateChanged);
    }
  }

  void _onStateChanged() {
    if (mounted && widget.active) setState(() {});
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Offstage(
    offstage: !widget.active,
    child: TickerMode(enabled: widget.active, child: widget.builder()),
  );
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final color = Color(state.selectedColor);
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: _PageHeader(
            title: 'RGBElement',
            subtitle: 'Your space, in a new light.',
            leading: const _BrandMark(size: 44, iconSize: 26),
            trailing: _ConnectionPill(state: state),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, Space.s32),
          sliver: SliverList.list(
            children: [
              _LightHero(state: state, color: color),
              const SizedBox(height: Space.s24),
              Row(
                children: [
                  const _SectionHeading('Color studio'),
                  const Spacer(),
                  IconButton(
                    tooltip: state.hasFavorite(state.selectedColor)
                        ? 'Remove from favorites'
                        : 'Save color',
                    onPressed: () => state.toggleFavorite(),
                    icon: Icon(
                      state.hasFavorite(state.selectedColor)
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: context.zora.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.s8),
              _ColorWheel(state: state),
              Padding(
                padding: const EdgeInsets.only(
                  top: Space.s4,
                  bottom: Space.s12,
                ),
                child: Text(
                  'Drag around the ring to choose a color',
                  style: TextStyle(fontSize: 12, color: context.zora.textMuted),
                ),
              ),
              _SliderCard(
                icon: Icons.color_lens_outlined,
                title: 'Color richness',
                helper: 'Adjusts how vivid the color looks.',
                value: (HSVColor.fromColor(color).saturation * 100).round(),
                suffix:
                    '${(HSVColor.fromColor(color).saturation * 100).round()}%',
                onChanged: (value) => state.setColorRichness(value.round()),
              ),
              const SizedBox(height: Space.s12),
              _SliderCard(
                icon: Icons.brightness_6_rounded,
                title: 'Brightness',
                helper: 'Adjusts how much light the strip emits.',
                value: state.brightness,
                suffix: '${state.brightness}%',
                onChanged: (value) => state.setBrightness(value.round()),
              ),
              const SizedBox(height: Space.s24),
              _FavoriteColors(state: state),
              const SizedBox(height: Space.s24),
              _AdvancedControls(state: state),
              const SizedBox(height: Space.s24),
              Row(
                children: [
                  const _SectionHeading('Quick palette'),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: state.demo,
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: const Text('Color tour'),
                  ),
                ],
              ),
              const SizedBox(height: Space.s8),
              _PresetPalette(state: state),
              const SizedBox(height: Space.s24),
              _SectionHeading('Saved looks'),
              const SizedBox(height: Space.s12),
              if (state.scenes.isEmpty)
                _EmptyHint(
                  icon: Icons.bookmark_add_outlined,
                  text:
                      'Save a color, effect and brightness together in Studio.',
                )
              else
                SizedBox(
                  height: 83,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: math.min(state.scenes.length, 6),
                    separatorBuilder: (_, _) => const SizedBox(width: 9),
                    itemBuilder: (context, index) =>
                        _SceneChip(state: state, scene: state.scenes[index]),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LightHero extends StatelessWidget {
  const _LightHero({required this.state, required this.color});
  final AppState state;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final z = context.zora;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final powerLabel = !state.isConnected
        ? 'Connect a light'
        : state.isOn
        ? 'Turn light off'
        : 'Turn light on';
    return Container(
      padding: const EdgeInsets.all(Space.s20),
      decoration: BoxDecoration(
        color: z.surface,
        borderRadius: BorderRadius.circular(Radii.sheet),
        border: Border.all(color: z.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                state.isConnected
                    ? Icons.bluetooth_connected_rounded
                    : Icons.bluetooth_disabled_rounded,
                size: 18,
                color: z.text,
              ),
              const SizedBox(width: Space.s8),
              Expanded(
                child: Text(
                  state.deviceName ?? 'Your ambient light',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ZoraText.secondary.copyWith(
                    fontWeight: FontWeight.w600,
                    color: z.textSecondary,
                  ),
                ),
              ),
              if (state.rssi != null)
                Text(
                  '${state.rssi} dBm',
                  style: ZoraText.label.copyWith(
                    color: z.textSecondary,
                    fontFeatures: ZoraText.tabular,
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.s20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Live preview of the strip's color: product content, kept in
              // its own region so the surrounding UI stays grayscale.
              Semantics(
                label: 'Current light color preview',
                child: AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : StudioMotion.state,
                  curve: StudioMotion.standard,
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: state.isOn ? color : color.withValues(alpha: .35),
                    borderRadius: BorderRadius.circular(Radii.card),
                    border: Border.all(color: z.borderStrong),
                  ),
                ),
              ),
              const SizedBox(width: Space.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.isOn ? 'Your light is on' : 'Ready when you are',
                      style: ZoraText.title.copyWith(color: z.text),
                    ),
                    const SizedBox(height: Space.s4),
                    Text(
                      state.isConnected
                          ? 'Tap the switch to ${state.isOn ? 'wind down' : 'bring it to life'}'
                          : !state.hasSavedLights
                          ? 'Connect a light to start creating'
                          : state.isConnecting
                          ? 'Reconnecting to your saved lights…'
                          : 'Saved · reconnect from Lights',
                      style: ZoraText.label.copyWith(
                        fontWeight: FontWeight.w400,
                        color: z.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.s8),
              Semantics(
                button: true,
                toggled: state.isConnected ? state.isOn : null,
                label: powerLabel,
                excludeSemantics: true,
                child: Tooltip(
                  message: powerLabel,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Radii.card),
                    onTap: () => state.isConnected
                        ? state.setPower(!state.isOn)
                        : state.selectTab(3),
                    child: AnimatedContainer(
                      duration: reduceMotion
                          ? Duration.zero
                          : StudioMotion.state,
                      curve: StudioMotion.standard,
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: state.isOn ? z.primary : z.surface,
                        borderRadius: BorderRadius.circular(Radii.card),
                        border: Border.all(
                          color: state.isOn ? z.primary : z.borderStrong,
                        ),
                      ),
                      child: Icon(
                        state.isOn
                            ? Icons.power_settings_new_rounded
                            : Icons.power_off_rounded,
                        color: state.isOn ? z.onPrimary : z.text,
                        size: 26,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ColorWheel extends StatelessWidget {
  const _ColorWheel({required this.state});
  final AppState state;

  void _update(Offset local, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final delta = local - center;
    final radius = math.min(size.width, size.height) / 2;
    if (delta.distance < radius * .78) return;
    final hue = (math.atan2(delta.dy, delta.dx) * 180 / math.pi + 360) % 360;
    state.setHue(hue);
  }

  @override
  Widget build(BuildContext context) {
    final selected = Color(state.selectedColor);
    return Center(
      child: SizedBox(
        width: 248,
        height: 248,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            final hsv = HSVColor.fromColor(selected);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (details) => _update(details.localPosition, size),
              onPanUpdate: (details) => _update(details.localPosition, size),
              child: CustomPaint(
                painter: _WheelPainter(
                  hsv,
                  context.zora.canvas,
                  context.zora.text,
                ),
                child: Center(
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected,
                      border: Border.all(
                        color: context.zora.borderStrong,
                        width: 1,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter(this.hsv, this.surfaceColor, this.inkColor);
  final HSVColor hsv;
  final Color surfaceColor;
  final Color inkColor;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final ringPaint = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0xffff5252), // studio-allow
          Color(0xffffdc52), // studio-allow
          Color(0xff54ee89), // studio-allow
          Color(0xff48d6ff), // studio-allow
          Color(0xff7964ff), // studio-allow
          Color(0xffed56d1), // studio-allow
          Color(0xffff5252), // studio-allow
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, ringPaint);
    final inside = radius * .78;
    canvas.drawCircle(center, inside, Paint()..color = surfaceColor);
    canvas.drawCircle(
      center,
      inside,
      Paint()
        ..color = surfaceColor.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final pos = Offset(
      center.dx + math.cos(hsv.hue * math.pi / 180) * radius * .89,
      center.dy + math.sin(hsv.hue * math.pi / 180) * radius * .89,
    );
    // Thumb: ink ring plus a paper gap so it reads on every hue and theme.
    canvas.drawCircle(pos, 11, Paint()..color = inkColor);
    canvas.drawCircle(pos, 9, Paint()..color = surfaceColor);
    canvas.drawCircle(pos, 6.5, Paint()..color = hsv.toColor());
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) =>
      oldDelegate.hsv != hsv ||
      oldDelegate.surfaceColor != surfaceColor ||
      oldDelegate.inkColor != inkColor;
}

class _FavoriteColors extends StatelessWidget {
  const _FavoriteColors({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final colors = state.favorites.isEmpty
        ? [
            0xffff6b6b,
            0xffffc857,
            0xffb2ed79,
            0xff59d4bd,
            0xff7c8cff,
            0xffd28bff,
          ]
        : state.favorites.take(8).toList();
    final z = context.zora;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: Space.s4,
      runSpacing: Space.s4,
      children: colors.map((value) {
        final swatch = Color(0xff000000 | value);
        final selected = swatch == Color(state.selectedColor);
        return Semantics(
          button: true,
          selected: selected,
          label: 'Favorite color ${_hex(swatch)}',
          child: InkWell(
            onTap: () => state.setColor(0xff000000 | value),
            customBorder: const CircleBorder(),
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? z.text : Colors.transparent, // studio-allow
                  width: StudioLayout.focusRing,
                ),
              ),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: swatch,
                  shape: BoxShape.circle,
                  border: Border.all(color: z.borderSubtle),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _AdvancedControls extends StatelessWidget {
  const _AdvancedControls({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => Container(
    decoration: _panel(context),
    child: ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: Space.s16),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      leading: const Icon(Icons.tune_rounded, size: 20),
      title: const Text(
        'Fine tune',
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: Text(
        'Temperature, motion & sound',
        style: ZoraText.label.copyWith(
          fontWeight: FontWeight.w400,
          color: context.zora.textSecondary,
        ),
      ),
      shape: const RoundedRectangleBorder(),
      collapsedShape: const RoundedRectangleBorder(),
      children: [
        if (state.supportsTemperature)
          _SliderLine(
            icon: Icons.thermostat_rounded,
            title: 'Warmth',
            value: state.temperature,
            onChanged: (v) => state.setTemperature(v.round()),
          ),
        _SliderLine(
          icon: Icons.speed_rounded,
          title: 'Effect speed',
          value: state.speed,
          onChanged: (v) => state.setSpeed(v.round()),
        ),
        if (state.supportsMic)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('React to music', style: TextStyle(fontSize: 14)),
            subtitle: const Text(
              'Uses the controller’s built-in microphone',
              style: TextStyle(fontSize: 12),
            ),
            secondary: const Icon(Icons.graphic_eq_rounded, size: 20),
            value: state.isMicOn,
            onChanged: state.setMic,
          ),
      ],
    ),
  );
}

class _SliderCard extends StatelessWidget {
  const _SliderCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.suffix,
    required this.onChanged,
    this.helper,
  });
  final IconData icon;
  final String title;
  final int value;
  final String suffix;
  final ValueChanged<double> onChanged;
  final String? helper;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    decoration: _panel(context),
    child: Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: context.zora.text),
            const SizedBox(width: Space.s8),
            Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            Text(
              suffix,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: context.zora.text,
                fontFeatures: ZoraText.tabular,
              ),
            ),
          ],
        ),
        if (helper != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 26, top: 4),
              child: Text(
                helper!,
                style: TextStyle(fontSize: 12, color: context.zora.textMuted),
              ),
            ),
          ),
        Slider(
          value: value.toDouble(),
          min: 0,
          max: 100,
          label: suffix,
          semanticFormatterCallback: (_) => '$title $suffix',
          onChanged: onChanged,
        ),
      ],
    ),
  );
}

class _SliderLine extends StatelessWidget {
  const _SliderLine({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
  });
  final IconData icon;
  final String title;
  final int value;
  final ValueChanged<double> onChanged;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: context.zora.textSecondary),
      const SizedBox(width: 10),
      SizedBox(
        width: 82,
        child: Text(title, style: const TextStyle(fontSize: 12)),
      ),
      Expanded(
        child: Slider(
          value: value.toDouble(),
          min: 0,
          max: 100,
          semanticFormatterCallback: (v) => '$title ${v.round()}%',
          onChanged: onChanged,
        ),
      ),
      SizedBox(
        width: 40,
        child: Text(
          '$value%',
          textAlign: TextAlign.end,
          style: const TextStyle(fontSize: 12, fontFeatures: ZoraText.tabular),
        ),
      ),
    ],
  );
}

class _PresetPalette extends StatelessWidget {
  const _PresetPalette({required this.state});
  final AppState state;
  static const presets = [
    0xffff6577,
    0xffffbd66,
    0xffd7ed70,
    0xff6fe2a5,
    0xff62d9d2,
    0xff71a9ff,
    0xff9b86ff,
    0xffd580ec,
    0xfffff1d3,
  ];
  @override
  Widget build(BuildContext context) {
    final z = context.zora;
    return Wrap(
      spacing: Space.s8,
      runSpacing: Space.s8,
      children: presets.map((value) {
        final favorite = state.hasFavorite(value);
        final selected = Color(value) == Color(state.selectedColor);
        return Semantics(
          button: true,
          selected: selected,
          label:
              'Preset ${_hex(Color(value))}${favorite ? ', favorite' : ''}. Long press to ${favorite ? 'remove from' : 'add to'} favorites',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.control),
            onTap: () => state.setColor(value, debounce: false),
            onLongPress: () => state.toggleFavorite(value),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.bottomRight,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Color(value),
                borderRadius: BorderRadius.circular(Radii.control),
                border: Border.all(
                  color: selected ? z.text : z.borderSubtle,
                  width: selected ? StudioLayout.focusRing : 1,
                ),
              ),
              child: favorite
                  ? Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: z.scrim,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.favorite_rounded,
                        size: 11,
                        color: z.onMedia,
                      ),
                    )
                  : null,
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _EffectsTab extends StatefulWidget {
  const _EffectsTab({required this.state});
  final AppState state;
  @override
  State<_EffectsTab> createState() => _EffectsTabState();
}

class _EffectsTabState extends State<_EffectsTab> {
  final search = TextEditingController();
  String query = '';
  int filter = 0;
  List<int> get matches {
    final effects = widget.state.effects;
    final category = switch (filter) {
      1 => EffectCategory.flow,
      2 => EffectCategory.pulse,
      3 => EffectCategory.ambient,
      _ => null,
    };
    return List.generate(effects.length, (i) => i)
        .where(
          (i) =>
              effects[i].name.toLowerCase().contains(query.toLowerCase()) &&
              (category == null || i == 0 || effects[i].category == category),
        )
        .toList();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const _PageHeader(
        title: 'Effects',
        subtitle: 'Give your light a little motion.',
        icon: Icons.auto_awesome_rounded,
      ),
      _EffectScopeNote(state: widget.state),
      Padding(
        padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, Space.s12),
        child: TextField(
          controller: search,
          onChanged: (value) => setState(() => query = value),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: 'Find a look or effect',
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      search.clear();
                      setState(() => query = '');
                    },
                    icon: const Icon(Icons.close_rounded),
                  ),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
      SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: _gutter),
          children: [
            for (final entry in const [
              (0, 'All'),
              (1, 'Flow'),
              (2, 'Pulse'),
              (3, 'Ambient'),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(entry.$2),
                  selected: filter == entry.$1,
                  onSelected: (_) => setState(() => filter = entry.$1),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(
          _gutter,
          Space.s8,
          _gutter,
          Space.s8,
        ),
        child: Row(
          children: [
            Text(
              '${matches.length} looks',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: context.zora.text,
                fontFeatures: ZoraText.tabular,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.speed_rounded,
              size: 16,
              color: context.zora.textSecondary,
            ),
            Expanded(
              child: Slider(
                value: widget.state.speed.toDouble(),
                min: 0,
                max: 100,
                onChanged: (v) => widget.state.setSpeed(v.round()),
              ),
            ),
            Text(
              '${widget.state.speed}%',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      Expanded(
        child: matches.isEmpty
            ? const Center(
                child: _EmptyHint(
                  icon: Icons.search_off_rounded,
                  text: 'No effects found. Try another search.',
                ),
              )
            : GridView.builder(
                padding: const EdgeInsets.fromLTRB(
                  _gutter,
                  Space.s4,
                  _gutter,
                  Space.s24,
                ),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: Space.s12,
                  crossAxisSpacing: Space.s12,
                  childAspectRatio: 1.65,
                ),
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final i = matches[index];
                  final selected = widget.state.pattern == i;
                  final z = context.zora;
                  return InkWell(
                    onTap: () => widget.state.setPattern(i),
                    borderRadius: BorderRadius.circular(Radii.card),
                    child: Container(
                      padding: const EdgeInsets.all(Space.s12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Radii.card),
                        color: selected ? z.surfaceSubtle : z.surface,
                        border: Border.all(
                          color: selected ? z.text : z.borderSubtle,
                          width: selected ? StudioLayout.focusRing : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: selected ? z.primary : z.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(
                                    Radii.compact,
                                  ),
                                ),
                                child: Icon(
                                  i == 0
                                      ? Icons.circle_outlined
                                      : Icons.waves_rounded,
                                  color: selected ? z.onPrimary : z.text,
                                  size: 16,
                                ),
                              ),
                              const Spacer(),
                              if (selected)
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: z.text,
                                  semanticLabel: 'Active',
                                ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            widget.state.effects[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'LOOK ${i.toString().padLeft(3, '0')}',
                            style: TextStyle(
                              fontSize: 12,
                              letterSpacing: 1.4,
                              fontFeatures: ZoraText.tabular,
                              color: context.zora.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    ],
  );
}

class _StudioTab extends StatelessWidget {
  const _StudioTab({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      const SliverToBoxAdapter(
        child: _PageHeader(
          title: 'Studio',
          subtitle: 'Save a mood. Bring it back anytime.',
          icon: Icons.grid_view_rounded,
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, Space.s32),
        sliver: SliverList.list(
          children: [
            _StudioFeatureCard(state: state),
            const SizedBox(height: Space.s24),
            Row(
              children: [
                const _SectionHeading('Your looks'),
                const Spacer(),
                Text(
                  '${state.scenes.length} saved',
                  style: TextStyle(fontSize: 12, color: context.zora.textMuted),
                ),
              ],
            ),
            const SizedBox(height: Space.s12),
            if (state.scenes.isEmpty)
              _EmptyHint(
                icon: Icons.collections_bookmark_outlined,
                text: 'Your favorite moods will live here. Set a color and save your first look.',
              )
            else
              ...state.scenes.map(
                (scene) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _SceneCard(state: state, scene: scene),
                ),
              ),
            const SizedBox(height: Space.s24),
            const _SectionHeading('Recent activity'),
            const SizedBox(height: Space.s12),
            if (state.activity.isEmpty)
              _EmptyHint(
                icon: Icons.history_rounded,
                text: 'Your light activity will show up here.',
              )
            else
              ...state.activity
                  .take(8)
                  .map(
                    (line) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 6,
                            color: context.zora.textSecondary,
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              line,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ],
        ),
      ),
    ],
  );
}

class _StudioFeatureCard extends StatelessWidget {
  const _StudioFeatureCard({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final z = context.zora;
    return Container(
      padding: const EdgeInsets.all(Space.s20),
      decoration: BoxDecoration(
        color: z.surface,
        borderRadius: BorderRadius.circular(Radii.sheet),
        border: Border.all(color: z.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: z.text, size: 20),
              const SizedBox(width: Space.s8),
              Expanded(
                child: Text(
                  'Make it yours',
                  style: ZoraText.title.copyWith(color: z.text),
                ),
              ),
              // Current light color, shown as content.
              Semantics(
                label: 'Current color',
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Color(state.selectedColor),
                    borderRadius: BorderRadius.circular(Radii.compact),
                    border: Border.all(color: z.borderStrong),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s8),
          Text(
            'Save your current color, brightness and effect as one tap.',
            style: ZoraText.secondary.copyWith(color: z.textSecondary),
          ),
          const SizedBox(height: Space.s16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _saveLook(context, state),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Save current look'),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _saveLook(BuildContext context, AppState state) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => const _NameLookDialog(),
  );
  if (name != null && context.mounted) {
    state.saveScene(name);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('“$name” added to your looks')));
  }
}

class _NameLookDialog extends StatefulWidget {
  const _NameLookDialog();

  @override
  State<_NameLookDialog> createState() => _NameLookDialogState();
}

class _NameLookDialogState extends State<_NameLookDialog> {
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Name your look'),
    content: TextField(
      controller: _nameController,
      autofocus: true,
      maxLength: 24,
      decoration: const InputDecoration(hintText: 'e.g. Slow Sunday'),
      onSubmitted: (value) {
        final name = value.trim();
        if (name.isNotEmpty) Navigator.pop(context, name);
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final value = _nameController.text.trim();
          if (value.isNotEmpty) Navigator.pop(context, value);
        },
        child: const Text('Save'),
      ),
    ],
  );
}

class _SceneCard extends StatelessWidget {
  const _SceneCard({required this.state, required this.scene});
  final AppState state;
  final LightScene scene;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => state.applyScene(scene),
    onLongPress: () => _deleteScene(context, state, scene),
    borderRadius: BorderRadius.circular(Radii.card),
    child: Container(
      padding: const EdgeInsets.all(Space.s12),
      decoration: _panel(context),
      child: Row(
        children: [
          Container(
            width: 49,
            height: 49,
            decoration: BoxDecoration(
              color: Color(scene.color),
              borderRadius: BorderRadius.circular(Radii.control),
              border: Border.all(color: context.zora.borderSubtle),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scene.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${scene.brightness}% brightness  ·  ${_sceneEffectName(scene)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: context.zora.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Remove look',
            onPressed: () => _deleteScene(context, state, scene),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    ),
  );
}

Future<void> _deleteScene(
  BuildContext context,
  AppState state,
  LightScene scene,
) async {
  final remove = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Remove ${scene.name}?'),
      content: const Text('This saved look will be removed from Studio.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep it'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  if (remove == true) state.removeScene(scene);
}

class _SceneChip extends StatelessWidget {
  const _SceneChip({required this.state, required this.scene});
  final AppState state;
  final LightScene scene;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => state.applyScene(scene),
    borderRadius: BorderRadius.circular(Radii.card),
    child: Container(
      width: 140,
      padding: const EdgeInsets.all(10),
      decoration: _panel(context),
      child: Row(
        children: [
          Container(
            width: 33,
            height: 48,
            decoration: BoxDecoration(
              color: Color(scene.color),
              borderRadius: BorderRadius.circular(Radii.compact),
              border: Border.all(color: context.zora.borderSubtle),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              scene.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );
}

class _DevicesTab extends StatelessWidget {
  const _DevicesTab({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final z = context.zora;
    final lights = state.lights;
    final nearby = state.devices;
    return Column(
      children: [
        _PageHeader(
          title: 'Lights',
          subtitle: 'Connect several and control them together.',
          icon: Icons.bluetooth_rounded,
          trailing: IconButton(
            tooltip: 'Scan again',
            onPressed: state.scan,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, Space.s16),
            children: [
              if (state.errorMessage != null) ...[
                _ErrorBanner(
                  message: state.errorMessage!,
                  onDismiss: state.clearError,
                ),
                const SizedBox(height: Space.s12),
              ],
              if (lights.isNotEmpty) ...[
                Row(
                  children: [
                    const _SectionHeading('Your lights'),
                    const Spacer(),
                    Text(
                      '${state.connectedCount} of ${lights.length} connected',
                      style: ZoraText.label.copyWith(
                        fontWeight: FontWeight.w400,
                        color: z.textSecondary,
                        fontFeatures: ZoraText.tabular,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.s12),
                for (final link in lights) ...[
                  _LightCard(state: state, link: link),
                  const SizedBox(height: Space.s12),
                ],
                const SizedBox(height: Space.s12),
              ],
              Row(
                children: [
                  const _SectionHeading('Nearby'),
                  const Spacer(),
                  if (state.isScanning)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  const SizedBox(width: Space.s8),
                  Text(
                    '${nearby.length} found',
                    style: ZoraText.label.copyWith(
                      fontWeight: FontWeight.w400,
                      color: z.textSecondary,
                      fontFeatures: ZoraText.tabular,
                    ),
                  ),
                ],
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Show all Bluetooth devices',
                  style: TextStyle(fontSize: 14),
                ),
                subtitle: const Text(
                  'For lights with unusual names',
                  style: TextStyle(fontSize: 12),
                ),
                value: state.showAllDevices,
                onChanged: state.setShowAllDevices,
              ),
              if (nearby.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.s24),
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: z.surfaceSubtle,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          state.isScanning
                              ? Icons.radar_rounded
                              : Icons.bluetooth_searching_rounded,
                          color: z.text,
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: Space.s12),
                      Text(
                        state.isScanning
                            ? 'Looking for lights…'
                            : lights.isEmpty
                            ? 'Let’s find your light'
                            : 'Add another light',
                        style: ZoraText.title.copyWith(color: z.text),
                      ),
                      const SizedBox(height: Space.s4),
                      Text(
                        'Power the controller and keep it close. Works with LEDDMX, ELK-BLEDOM, MELK, Triones, LEDBLE and SP110E controllers.',
                        textAlign: TextAlign.center,
                        style: ZoraText.secondary.copyWith(
                          color: z.textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (final result in nearby) ...[
                  _DeviceRow(
                    name: AppState.nameOf(result),
                    rssi: result.rssi,
                    detail: guessFamily(AppState.nameOf(result)).label,
                    connecting: state.isConnectingTo(
                      result.device.remoteId.str,
                    ),
                    connected: false,
                    onTap: () => state.connect(result.device),
                  ),
                  const SizedBox(height: Space.s8),
                ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            _gutter,
            Space.s8,
            _gutter,
            Space.s16,
          ),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: state.isScanning ? state.stopScan : state.scan,
              icon: Icon(
                state.isScanning
                    ? Icons.stop_circle_outlined
                    : Icons.radar_rounded,
              ),
              label: Text(
                state.isScanning ? 'Stop searching' : 'Scan for lights',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LightCard extends StatelessWidget {
  const _LightCard({required this.state, required this.link});
  final AppState state;
  final LightLink link;

  @override
  Widget build(BuildContext context) {
    final z = context.zora;
    final connected = link.isConnected;
    final status = connected
        ? 'Connected'
        : link.isConnecting
        ? 'Connecting…'
        : link.error != null
        ? 'Not connected · tap Reconnect'
        : 'Not connected';
    final protocol =
        link.driver?.label ??
        '${link.family.label}${link.saved.override == null ? '' : ' (manual)'}';
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s16,
        Space.s12,
        Space.s4,
        Space.s4,
      ),
      decoration: BoxDecoration(
        color: z.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: connected ? z.borderStrong : z.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                connected
                    ? Icons.lightbulb_rounded
                    : Icons.lightbulb_outline_rounded,
                color: z.text,
                size: 24,
              ),
              const SizedBox(width: Space.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      link.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ZoraText.secondary.copyWith(
                        fontWeight: FontWeight.w700,
                        color: z.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        status,
                        protocol,
                        if (connected && link.rssi != null) '${link.rssi} dBm',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ZoraText.label.copyWith(
                        fontWeight: FontWeight.w400,
                        color: z.textSecondary,
                        fontFeatures: ZoraText.tabular,
                      ),
                    ),
                  ],
                ),
              ),
              if (link.isConnecting)
                const Padding(
                  padding: EdgeInsets.all(Space.s12),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else if (connected)
                IconButton(
                  tooltip: link.isOn
                      ? 'Turn ${link.name} off'
                      : 'Turn ${link.name} on',
                  isSelected: link.isOn,
                  style: IconButton.styleFrom(
                    backgroundColor: link.isOn ? z.primary : z.surface,
                    foregroundColor: link.isOn ? z.onPrimary : z.text,
                    side: BorderSide(
                      color: link.isOn ? z.primary : z.borderStrong,
                    ),
                  ),
                  onPressed: () => state.setLightPower(link, !link.isOn),
                  icon: Icon(
                    link.isOn
                        ? Icons.power_settings_new_rounded
                        : Icons.power_off_rounded,
                  ),
                ),
              const SizedBox(width: Space.s4),
              PopupMenuButton<String>(
                tooltip: 'More for ${link.name}',
                onSelected: (value) => _onAction(context, value),
                itemBuilder: (_) => [
                  if (connected)
                    const PopupMenuItem(
                      value: 'identify',
                      child: Text('Blink to identify'),
                    ),
                  const PopupMenuItem(value: 'rename', child: Text('Rename')),
                  const PopupMenuItem(
                    value: 'protocol',
                    child: Text('Protocol…'),
                  ),
                  if (connected || link.isConnecting)
                    const PopupMenuItem(
                      value: 'disconnect',
                      child: Text('Disconnect'),
                    ),
                  const PopupMenuItem(value: 'forget', child: Text('Forget')),
                ],
              ),
            ],
          ),
          const SizedBox(height: Space.s8),
          Divider(height: 1, color: z.borderSubtle, endIndent: Space.s12),
          Container(
            height: Space.s48,
            padding: const EdgeInsets.only(right: Space.s8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Use in Control and Effects',
                    semanticsLabel: 'Use ${link.name} in Control and Effects',
                    style: ZoraText.secondary.copyWith(color: z.text),
                  ),
                ),
                if (!connected && !link.isConnecting)
                  TextButton.icon(
                    onPressed: () => state.reconnectLight(link),
                    icon: const Icon(
                      Icons.bluetooth_connected_rounded,
                      size: 18,
                    ),
                    label: const Text('Reconnect'),
                  ),
                Switch(
                  value: link.saved.included,
                  onChanged: (v) => state.setIncluded(link, v),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onAction(BuildContext context, String action) async {
    switch (action) {
      case 'identify':
        await state.identify(link);
      case 'rename':
        final name = await showDialog<String>(
          context: context,
          builder: (_) => _TextPromptDialog(
            title: 'Rename light',
            initial: link.name,
            hint: 'e.g. Desk strip',
            action: 'Rename',
          ),
        );
        if (name != null) state.renameLight(link, name);
      case 'protocol':
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (_) => _ProtocolDialog(state: state, link: link),
        );
      case 'disconnect':
        await state.disconnectLight(link);
      case 'forget':
        if (!context.mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Forget ${link.name}?'),
            content: const Text(
              'RGBElement will disconnect and stop reconnecting to this light. You can add it again by scanning.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep it'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Forget light'),
              ),
            ],
          ),
        );
        if (ok == true) await state.forgetLight(link);
    }
  }
}

class _ProtocolDialog extends StatelessWidget {
  const _ProtocolDialog({required this.state, required this.link});
  final AppState state;
  final LightLink link;

  @override
  Widget build(BuildContext context) {
    final current = link.saved.override;
    Widget option(LightFamily? family, String title, String subtitle) {
      final selected = current == family;
      return ListTile(
        selected: selected,
        selectedColor: context.zora.text,
        leading: Icon(
          selected
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_unchecked_rounded,
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        onTap: () {
          Navigator.pop(context);
          state.setProtocolOverride(link, family);
        },
      );
    }

    return SimpleDialog(
      title: const Text('Protocol'),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(
            'Automatic works for most lights. Pick one manually if the light connects but ignores controls.',
            style: ZoraText.secondary.copyWith(
              color: context.zora.textSecondary,
            ),
          ),
        ),
        option(null, 'Automatic', 'Detect from name and Bluetooth services'),
        for (final family in LightFamily.values)
          option(family, family.label, family.detail),
      ],
    );
  }
}

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.hint,
    required this.action,
    this.initial = '',
  });
  final String title, hint, action, initial;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isNotEmpty) Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 24,
      decoration: InputDecoration(hintText: widget.hint),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: Text(widget.action)),
    ],
  );
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.name,
    required this.rssi,
    required this.connecting,
    required this.connected,
    required this.onTap,
    this.detail,
  });
  final String? detail;
  final String name;
  final int rssi;
  final bool connecting;
  final bool connected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    onTap: connecting ? null : onTap,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.card),
      side: BorderSide(
        color: connected ? context.zora.text : context.zora.borderSubtle,
        width: connected ? StudioLayout.focusRing : 1,
      ),
    ),
    tileColor: context.zora.surface,
    leading: Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: context.zora.surfaceSubtle,
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Icon(Icons.lightbulb_outline_rounded, color: context.zora.text),
    ),
    title: Text(
      name.isEmpty ? 'Bluetooth light' : name,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      ['$rssi dBm', _signalLabel(rssi), ?detail].join('  ·  '),
      style: const TextStyle(fontSize: 12, fontFeatures: ZoraText.tabular),
    ),
    trailing: connecting
        ? const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(
            connected
                ? Icons.check_circle_rounded
                : Icons.arrow_forward_ios_rounded,
            size: connected ? 20 : 14,
            color: context.zora.text,
            semanticLabel: connected ? 'Connected' : null,
          ),
  );
}

String _signalLabel(int rssi) => rssi > -55
    ? 'Excellent signal'
    : rssi > -70
    ? 'Good signal'
    : 'Weak signal';

class _SettingsTab extends StatelessWidget {
  const _SettingsTab({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      const SliverToBoxAdapter(
        child: _PageHeader(
          title: 'Settings',
          subtitle: 'Make RGBElement feel like yours.',
          icon: Icons.settings_rounded,
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, Space.s32),
        sliver: SliverList.list(
          children: [
            const _SectionHeading('Appearance'),
            const SizedBox(height: Space.s12),
            SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: Space.s16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.card),
              ),
              tileColor: context.zora.surface,
              title: const Text(
                'Dark appearance',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'A calmer look for nighttime',
                style: TextStyle(fontSize: 12),
              ),
              value: state.isDark,
              onChanged: state.setDark,
              secondary: const Icon(Icons.dark_mode_outlined),
            ),
            const SizedBox(height: Space.s24),
            const _SectionHeading('Supported controllers'),
            const SizedBox(height: Space.s12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: Space.s4),
              decoration: _panel(context),
              child: Column(
                children: [
                  for (final family in LightFamily.values)
                    ListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: Space.s16,
                      ),
                      leading: const Icon(Icons.check_rounded, size: 20),
                      minLeadingWidth: Space.s24,
                      title: Text(
                        family.label,
                        style: ZoraText.secondary.copyWith(
                          fontWeight: FontWeight.w600,
                          color: context.zora.text,
                        ),
                      ),
                      subtitle: Text(
                        family.detail,
                        style: ZoraText.label.copyWith(
                          fontWeight: FontWeight.w400,
                          color: context.zora.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.s24),
            const _SectionHeading('LEDDMX firmware'),
            const SizedBox(height: Space.s4),
            Text(
              'Only affects LEDDMX lights. Change one option at a time if a light connects but ignores controls.',
              style: ZoraText.label.copyWith(
                fontWeight: FontWeight.w400,
                color: context.zora.textSecondary,
              ),
            ),
            const SizedBox(height: Space.s12),
            Container(
              decoration: _panel(context),
              child: Column(
                children: [
                  _SettingsChoice(
                    title: 'Frame style',
                    subtitle: state.options.framePad == 0xff
                        ? 'Standard · 7B FF … BF'
                        : 'Alternate · 7B 04 … BF',
                    icon: Icons.data_object_rounded,
                    value: state.options.framePad == 0xff
                        ? 'standard'
                        : 'alternate',
                    options: const {
                      'standard': 'Standard',
                      'alternate': 'Alternate',
                    },
                    onChanged: (v) => state.updateOptions(
                      ProtocolOptions(
                        framePad: v == 'standard' ? 0xff : 0x04,
                        colorDataByte7: state.options.colorDataByte7,
                        powerOn: state.options.powerOn,
                        powerOff: state.options.powerOff,
                      ),
                    ),
                  ),
                  const Divider(height: 1, indent: 54),
                  _SettingsChoice(
                    title: 'Color byte 7',
                    subtitle: state.options.colorDataByte7 == 0
                        ? '0x00 · LEDDMX color format'
                        : '0xFF · LED LAMP variant',
                    icon: Icons.palette_outlined,
                    value: state.options.colorDataByte7.toString(),
                    options: const {'0': '0x00', '255': '0xFF'},
                    onChanged: (v) => state.updateOptions(
                      ProtocolOptions(
                        framePad: state.options.framePad,
                        colorDataByte7: int.parse(v),
                        powerOn: state.options.powerOn,
                        powerOff: state.options.powerOff,
                      ),
                    ),
                  ),
                  const Divider(height: 1, indent: 54),
                  _SettingsChoice(
                    title: 'Power command',
                    subtitle: state.options.powerOn == 1
                        ? 'Newer controller · 01 / 00'
                        : 'Legacy controller · 03 / 02',
                    icon: Icons.power_settings_new_rounded,
                    value: state.options.powerOn.toString(),
                    options: const {
                      '1': 'New · 01 / 00',
                      '3': 'Older · 03 / 02',
                    },
                    onChanged: (v) => state.updateOptions(
                      ProtocolOptions(
                        framePad: state.options.framePad,
                        colorDataByte7: state.options.colorDataByte7,
                        powerOn: int.parse(v),
                        powerOff: v == '1' ? 0 : 2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.s24),
            const _SectionHeading('Sleep timer'),
            const SizedBox(height: Space.s12),
            Container(
              padding: const EdgeInsets.all(Space.s16),
              decoration: _panel(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.nightlight_round,
                        size: 18,
                        color: context.zora.text,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          state.sleepMinutes == null
                              ? 'Turn off automatically'
                              : 'Turns off in ${state.sleepMinutes} min',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (state.sleepMinutes != null)
                        TextButton(
                          onPressed: () => state.setSleepTimer(null),
                          child: const Text('Cancel'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final minutes in [15, 30, 60, 120])
                        ChoiceChip(
                          label: Text('$minutes min'),
                          selected: state.sleepMinutes == minutes,
                          onSelected: (_) => state.setSleepTimer(minutes),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.s24),
            const _SectionHeading('About'),
            const SizedBox(height: Space.s12),
            Container(
              padding: const EdgeInsets.all(Space.s16),
              decoration: _panel(context),
              child: Row(
                children: [
                  const _BrandMark(size: 40, iconSize: 24),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'RGBElement',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Made for your light · v$appVersion',
                          style: TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'About RGBElement',
                    onPressed: () => showAboutDialog(
                      context: context,
                      applicationName: 'RGBElement',
                      applicationVersion: appVersion,
                      applicationLegalese: 'An independent companion for Bluetooth LED controllers. Not affiliated with any controller maker.',
                    ),
                    icon: const Icon(Icons.info_outline_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _SettingsChoice extends StatelessWidget {
  const _SettingsChoice({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final String title, subtitle, value;
  final IconData icon;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, size: 19),
    title: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
    ),
    subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
    trailing: PopupMenuButton<String>(
      tooltip: 'Change $title',
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => options.entries
          .map((e) => PopupMenuItem(value: e.key, child: Text(e.value)))
          .toList(),
      child: const Icon(Icons.chevron_right_rounded),
    ),
  );
}

/// Horizontal page gutter shared by every tab.
const double _gutter = Space.s20;

/// The one top bar every tab uses: 44dp leading tile, title, subtitle and an
/// optional trailing action, inset by the page gutter.
class _PageHeader extends StatelessWidget {
  const _PageHeader({
    required this.title,
    required this.subtitle,
    this.icon,
    this.leading,
    this.trailing,
  });
  final String title, subtitle;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final z = context.zora;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        _gutter,
        Space.s16,
        _gutter - Space.s4,
        Space.s16,
      ),
      child: SizedBox(
        height: Space.s48,
        child: Row(
          children: [
            leading ??
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: z.surfaceSubtle,
                    borderRadius: BorderRadius.circular(Radii.control),
                  ),
                  child: Icon(icon, color: z.text, size: 22),
                ),
            const SizedBox(width: Space.s12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ZoraText.h3.copyWith(color: z.text, height: 1.15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ZoraText.label.copyWith(
                      fontWeight: FontWeight.w400,
                      color: z.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: Space.s8),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

class _ConnectionPill extends StatelessWidget {
  const _ConnectionPill({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => state.selectTab(3),
    borderRadius: BorderRadius.circular(30),
    child: Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s12,
        vertical: Space.s8,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        color: context.zora.surface,
        border: Border.all(color: context.zora.borderStrong),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            // Filled dot = connected, hollow ring = not connected.
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: state.isConnected
                  ? context.zora.text
                  : Colors.transparent, // studio-allow
              border: Border.all(color: context.zora.text, width: 1.5),
            ),
          ),
          const SizedBox(width: Space.s8),
          Text(
            state.connectionLabel,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: ZoraText.title.copyWith(color: context.zora.text));
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(Space.s16),
    decoration: _panel(context),
    child: Row(
      children: [
        Icon(icon, size: 22, color: context.zora.text),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: context.zora.textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
}

String _sceneEffectName(LightScene scene) {
  if (scene.pattern == 0) return 'Solid color';
  final family = LightFamily.byName(scene.family) ?? LightFamily.leddmx;
  final catalog = switch (family) {
    LightFamily.leddmx => leddmxEffects,
    LightFamily.elk => elkEffects,
    LightFamily.triones => trionesEffects,
    LightFamily.sp110e => sp110eEffects,
  };
  return scene.pattern < catalog.length
      ? catalog[scene.pattern].name
      : 'Effect ${scene.pattern}';
}

/// Explains which lights the effect catalog applies to when the connected
/// lights use different protocols.
class _EffectScopeNote extends StatelessWidget {
  const _EffectScopeNote({required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    final family = state.activeDriver.label;
    final total = state.targets.length;
    final reached = state.targetsOf(state.activeFamily);
    final text = total == 0
        ? 'Showing $family effects. Connect a light to play them.'
        : reached == total
        ? '$family effects · plays on ${total == 1 ? 'your light' : 'all $total lights'}'
        : '$family effects · plays on $reached of $total lights. Others use a different protocol.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(_gutter, 0, _gutter, Space.s12),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: context.zora.textSecondary,
          ),
          const SizedBox(width: Space.s8),
          Expanded(
            child: Text(
              text,
              style: ZoraText.label.copyWith(
                fontWeight: FontWeight.w400,
                color: context.zora.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, this.onDismiss});
  final String message;
  final VoidCallback? onDismiss;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(Space.s12),
      decoration: BoxDecoration(
        color: context.zora.negativeSoft,
        borderRadius: BorderRadius.circular(Radii.control),
        border: Border.all(color: context.zora.borderStrong),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: context.zora.negativeText,
            size: 20,
            semanticLabel: 'Error',
          ),
          const SizedBox(width: Space.s8),
          Expanded(
            child: Text(
              message,
              style: ZoraText.secondary.copyWith(
                color: context.zora.negativeText,
              ),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              onPressed: onDismiss,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: context.zora.negativeText,
              ),
            ),
        ],
      ),
    ),
  );
}

/// App mark: three overlapping discs that add up to white, matching the
/// launcher icon. Brand artwork, so it keeps the dark canvas in both themes.
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size, required this.iconSize});
  final double size;
  final double iconSize;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'RGBElement',
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: StudioPalette.dark.canvas,
        borderRadius: BorderRadius.circular(
          size >= 64 ? Radii.sheet : Radii.control,
        ),
        border: Border.all(color: context.zora.borderSubtle),
      ),
      child: CustomPaint(painter: const _DiscMarkPainter(scale: .74)),
    ),
  );
}

class _DiscMarkPainter extends CustomPainter {
  const _DiscMarkPainter({required this.scale});
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final radius = size.width * scale * .30;
    final offset = radius * .62;
    // Each disc adds a third of white; plus-blending sums them to pure white
    // where all three overlap.
    final paint = Paint()
      ..color =
          const Color(0xFF555555) // studio-allow: brand artwork
      ..blendMode = BlendMode.plus;
    canvas.saveLayer(Offset.zero & size, Paint());
    for (final deg in const [-90.0, 30.0, 150.0]) {
      final a = deg * math.pi / 180;
      canvas.drawCircle(
        c + Offset(math.cos(a), math.sin(a)) * offset,
        radius,
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DiscMarkPainter old) => old.scale != scale;
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

BoxDecoration _panel(BuildContext context) => BoxDecoration(
  color: context.zora.surface,
  borderRadius: BorderRadius.circular(Radii.card),
  border: Border.all(color: context.zora.borderSubtle),
);
