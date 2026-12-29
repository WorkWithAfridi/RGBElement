// Protocol drivers for the budget Bluetooth LED controller families that
// RGB Element can talk to. Every byte layout here comes from the references
// listed in README.md#research-references; values that differ between
// firmware revisions are noted next to the code that sends them.

import '../data/pattern_catalog.dart';
import 'leddmx_protocol.dart';

/// Controller families RGB Element understands.
enum LightFamily {
  leddmx('LEDDMX', 'LED LAMP app · 7B … BF frames'),
  elk('ELK-BLEDOM', 'duoCo Strip / Lotus Lantern · 7E … EF frames'),
  triones('Triones', 'HappyLighting / LEDBLE · 56 … AA frames'),
  sp110e('SP110E', 'SP110E / SP105E pixel controllers');

  const LightFamily(this.label, this.detail);
  final String label;
  final String detail;

  static LightFamily? byName(String? name) =>
      LightFamily.values.where((f) => f.name == name).firstOrNull;
}

/// ELK-BLEDOM-style firmware variants that share the 7E … EF framing but
/// differ in power, brightness, effect and speed bytes.
enum ElkVariant { standard, bleddm, melk, bulb, ledble }

class EffectEntry {
  const EffectEntry(
    this.name,
    this.code, {
    this.category = EffectCategory.flow,
  });

  final String name;

  /// Firmware code to send. `null` means "solid color" (no effect running).
  final int? code;
  final EffectCategory category;
}

enum EffectCategory { flow, pulse, ambient }

/// What a light reported back, for families that support state readback.
class LightReadback {
  const LightReadback({this.isOn, this.color});
  final bool? isOn;
  final int? color; // 0xRRGGBB
}

typedef Frames = List<List<int>>;

const _uuidBase = '-0000-1000-8000-00805f9b34fb';
String _uuid16(String short) => '0000$short$_uuidBase';

abstract class LightDriver {
  const LightDriver();

  LightFamily get family;

  /// Short human label including the firmware variant.
  String get label => family.label;

  /// Writable characteristics this driver can use, in order of preference.
  List<String> get writeCharacteristics;

  /// Characteristics that deliver state notifications, if any.
  List<String> get notifyCharacteristics => const [];

  /// Frames to send right after connecting, with [handshakeGap] between them.
  Frames get handshake => const [];
  Duration get handshakeGap => Duration.zero;

  /// Pause between consecutive frames to the same light. Some firmware drops
  /// commands that arrive back to back.
  Duration get frameGap => const Duration(milliseconds: 20);

  bool get supportsTemperature => false;
  bool get supportsMic => false;
  bool get supportsSpeed => true;

  /// Effect catalog. Index 0 is always the "off / solid color" entry.
  List<EffectEntry> get effects;

  Frames power(bool on);

  /// Sets a static color. [brightness] is 0–100 and only used by firmware
  /// without a separate brightness command.
  Frames color(int rgb, {required int brightness});

  /// Sets brightness 0–100. [rgb] lets drivers without native dimming resend
  /// a scaled color instead.
  Frames brightness(int percent, {required int rgb});

  /// Warm-to-cool white balance, 0 = coolest, 100 = warmest.
  Frames temperature(int warmth) => const [];

  /// Starts [effect]. [speed] is 0–100 where higher is faster.
  Frames effect(
    EffectEntry effect, {
    required int speed,
    required int rgb,
    required int brightness,
  });

  /// Changes effect speed (0–100, higher is faster) while [current] runs.
  Frames speed(int speed, {required EffectEntry current});

  Frames mic(bool enabled) => const [];

  /// Frame that asks the light to report its state, if supported.
  List<int>? get statusRequest => null;

  LightReadback? parseStatus(List<int> data) => null;
}

int _r(int rgb) => (rgb >> 16) & 0xff;
int _g(int rgb) => (rgb >> 8) & 0xff;
int _b(int rgb) => rgb & 0xff;
int _pct(int v) => v.clamp(0, 100);

// ---------------------------------------------------------------------------
// LEDDMX (LED LAMP app): service FFE0, characteristic FFE1.
// ---------------------------------------------------------------------------

class LeddmxDriver extends LightDriver {
  const LeddmxDriver(this.options);
  final ProtocolOptions options;

  @override
  LightFamily get family => LightFamily.leddmx;
  @override
  List<String> get writeCharacteristics => [_uuid16('ffe1')];
  @override
  bool get supportsTemperature => true;
  @override
  bool get supportsMic => true;
  @override
  List<EffectEntry> get effects => leddmxEffects;

  @override
  Frames power(bool on) => [options.power(on)];
  @override
  Frames color(int rgb, {required int brightness}) => [
    options.color(_r(rgb), _g(rgb), _b(rgb)),
  ];
  @override
  Frames brightness(int percent, {required int rgb}) => [
    options.brightness(_pct(percent)),
  ];
  @override
  Frames temperature(int warmth) => [options.temperature(_pct(warmth))];
  @override
  Frames effect(
    EffectEntry effect, {
    required int speed,
    required int rgb,
    required int brightness,
  }) => [
    options.pattern(effect.code ?? 0),
    if (effect.code == null || effect.code == 0)
      options.color(_r(rgb), _g(rgb), _b(rgb)),
  ];
  @override
  Frames speed(int speed, {required EffectEntry current}) => [
    options.speed(_pct(speed)),
  ];
  @override
  Frames mic(bool enabled) => [options.mic(enabled)];
}

// ---------------------------------------------------------------------------
// ELK-BLEDOM family (duoCo Strip, Lotus Lantern, LED LAMP "ELK" devices).
// Write characteristic FFF3 (FFE1 on LEDBLE-branded variants).
// Source: dave-code-ruiz/elkbledom models.json.
// ---------------------------------------------------------------------------

class ElkDriver extends LightDriver {
  const ElkDriver(this.variant);
  final ElkVariant variant;

  @override
  LightFamily get family => LightFamily.elk;

  @override
  String get label => switch (variant) {
    ElkVariant.standard => 'ELK-BLEDOM',
    ElkVariant.bleddm => 'ELK-BLEDDM',
    ElkVariant.melk => 'MELK',
    ElkVariant.bulb => 'ELK-BULB',
    ElkVariant.ledble => 'LEDBLE (7E)',
  };

  @override
  List<String> get writeCharacteristics => variant == ElkVariant.ledble
      ? [_uuid16('ffe1'), _uuid16('fff3')]
      : [_uuid16('fff3'), _uuid16('ffe1')];

  @override
  Frames get handshake => variant == ElkVariant.melk
      ? const [
          [0x7e, 0x07, 0x83],
          [0x7e, 0x04, 0x04],
        ]
      : const [];

  @override
  Duration get handshakeGap => const Duration(seconds: 1);

  @override
  Duration get frameGap => variant == ElkVariant.bleddm
      ? const Duration(milliseconds: 300)
      : const Duration(milliseconds: 40);

  @override
  bool get supportsTemperature => true;

  @override
  List<EffectEntry> get effects => elkEffects;

  @override
  Frames power(bool on) {
    switch (variant) {
      case ElkVariant.standard:
        return [
          on
              ? [0x7e, 0x00, 0x04, 0xf0, 0x00, 0x01, 0xff, 0x00, 0xef]
              : [0x7e, 0x00, 0x04, 0x00, 0x00, 0x00, 0xff, 0x00, 0xef],
        ];
      case ElkVariant.bleddm:
        return [
          on
              ? [0x7e, 0x04, 0x04, 0xf0, 0x00, 0x01, 0xff, 0x00, 0xef]
              : [0x7e, 0x04, 0x04, 0x00, 0x00, 0x00, 0xff, 0x00, 0xef],
        ];
      case ElkVariant.melk:
      case ElkVariant.bulb:
      case ElkVariant.ledble:
        return [
          on
              ? [0x7e, 0x00, 0x04, 0x01, 0x00, 0x00, 0x00, 0x00, 0xef]
              : [0x7e, 0x00, 0x04, 0x00, 0x00, 0x00, 0xff, 0x00, 0xef],
        ];
    }
  }

  @override
  Frames color(int rgb, {required int brightness}) => [
    [0x7e, 0x00, 0x05, 0x03, _r(rgb), _g(rgb), _b(rgb), 0x00, 0xef],
  ];

  @override
  Frames brightness(int percent, {required int rgb}) {
    final i = _pct(percent);
    return switch (variant) {
      ElkVariant.standard => [
        [0x7e, 0x00, 0x01, i, 0xff, 0x00, 0xff, 0x00, 0xef],
      ],
      ElkVariant.ledble => [
        [0x7e, 0x00, 0x01, i, 0x00, 0x00, 0x00, 0x00, 0xef],
      ],
      _ => [
        [0x7e, 0x04, 0x01, i, 0xff, 0x00, 0xff, 0x00, 0xef],
      ],
    };
  }

  @override
  Frames temperature(int warmth) {
    final w = _pct(warmth);
    final c = 100 - w;
    return variant == ElkVariant.melk
        ? [
            [0x7e, 0x06, 0x05, 0x02, w, c, 0xff, 0x08, 0xef],
          ]
        : [
            [0x7e, 0x00, 0x05, 0x02, w, c, 0x00, 0x00, 0xef],
          ];
  }

  @override
  Frames effect(
    EffectEntry effect, {
    required int speed,
    required int rgb,
    required int brightness,
  }) {
    final code = effect.code;
    if (code == null) return color(rgb, brightness: brightness);
    final start = switch (variant) {
      ElkVariant.bleddm => [
        0x7e,
        0x05,
        0x03,
        code,
        0x03,
        0xff,
        0xff,
        0x00,
        0xef,
      ],
      ElkVariant.melk => [0x7e, 0x05, 0x03, code, 0x06, 0xff, 0xff, 0x00, 0xef],
      _ => [0x7e, 0x00, 0x03, code, 0x03, 0x00, 0x00, 0x00, 0xef],
    };
    return [start, ...this.speed(speed, current: effect)];
  }

  @override
  Frames speed(int speed, {required EffectEntry current}) {
    final v = _pct(speed);
    return switch (variant) {
      ElkVariant.bleddm || ElkVariant.melk => [
        [0x7e, 0x04, 0x02, v, 0xff, 0xff, 0xff, 0x00, 0xef],
      ],
      _ => [
        [0x7e, 0x00, 0x02, v, 0x00, 0x00, 0x00, 0x00, 0xef],
      ],
    };
  }
}

// ---------------------------------------------------------------------------
// Triones / HappyLighting / Zengge LEDBLE: write FFD9 (or FFE9), notify FFD4
// (or FFE4). Source: madhead/saberlight protocols/Triones/protocol.md.
// ---------------------------------------------------------------------------

class TrionesDriver extends LightDriver {
  const TrionesDriver();

  @override
  LightFamily get family => LightFamily.triones;
  @override
  List<String> get writeCharacteristics => [_uuid16('ffd9'), _uuid16('ffe9')];
  @override
  List<String> get notifyCharacteristics => [_uuid16('ffd4'), _uuid16('ffe4')];
  @override
  List<EffectEntry> get effects => trionesEffects;

  @override
  Frames power(bool on) => [
    on ? [0xcc, 0x23, 0x33] : [0xcc, 0x24, 0x33],
  ];

  /// No native dimming: brightness is applied by scaling the color.
  @override
  Frames color(int rgb, {required int brightness}) {
    final k = _pct(brightness) / 100;
    return [
      [
        0x56,
        (_r(rgb) * k).round(),
        (_g(rgb) * k).round(),
        (_b(rgb) * k).round(),
        0x00,
        0xf0,
        0xaa,
      ],
    ];
  }

  @override
  Frames brightness(int percent, {required int rgb}) =>
      color(rgb, brightness: percent);

  /// Speed byte: 0x01 is fastest. The reference's examples stop at 0x1F, so
  /// RGB Element maps 0–100 onto 0x1F (slow) … 0x01 (fast).
  static int speedByte(int speed) => 0x1f - (_pct(speed) * 0x1e ~/ 100);

  @override
  Frames effect(
    EffectEntry effect, {
    required int speed,
    required int rgb,
    required int brightness,
  }) {
    final code = effect.code;
    if (code == null) return color(rgb, brightness: brightness);
    return [
      [0xbb, code, speedByte(speed), 0x44],
    ];
  }

  @override
  Frames speed(int speed, {required EffectEntry current}) {
    final code = current.code;
    if (code == null) return const [];
    return [
      [0xbb, code, speedByte(speed), 0x44],
    ];
  }

  @override
  List<int> get statusRequest => const [0xef, 0x01, 0x77];

  /// 12-byte reply: 66 ?? PP MM ?? SS RR GG BB WW ?? 99.
  @override
  LightReadback? parseStatus(List<int> data) {
    if (data.length != 12 || data[0] != 0x66 || data[11] != 0x99) return null;
    final power = data[2] == 0x23
        ? true
        : data[2] == 0x24
        ? false
        : null;
    final color = data[3] == 0x41
        ? (data[6] << 16) | (data[7] << 8) | data[8]
        : null;
    return LightReadback(isOn: power, color: color);
  }
}

// ---------------------------------------------------------------------------
// SP110E / SP105E pixel controllers: characteristic FFE1, 4-byte frames with
// the command last. Source: roslovets/SP110E driver.py.
// ---------------------------------------------------------------------------

class Sp110eDriver extends LightDriver {
  const Sp110eDriver();

  @override
  LightFamily get family => LightFamily.sp110e;
  @override
  List<String> get writeCharacteristics => [_uuid16('ffe1')];
  @override
  List<EffectEntry> get effects => sp110eEffects;

  int _byte(int percent) => (_pct(percent) * 255 / 100).round();

  @override
  Frames power(bool on) => [
    [0x00, 0x00, 0x00, on ? 0xaa : 0xab],
  ];
  @override
  Frames color(int rgb, {required int brightness}) => [
    [_r(rgb), _g(rgb), _b(rgb), 0x1e],
  ];
  @override
  Frames brightness(int percent, {required int rgb}) => [
    [_byte(percent), 0x00, 0x00, 0x2a],
  ];
  @override
  Frames effect(
    EffectEntry effect, {
    required int speed,
    required int rgb,
    required int brightness,
  }) {
    final code = effect.code;
    if (code == null) {
      return [
        [0x00, 0x00, 0x00, 0x06],
        ...color(rgb, brightness: brightness),
      ];
    }
    return [
      [code, 0x00, 0x00, 0x2c],
      ...this.speed(speed, current: effect),
    ];
  }

  @override
  Frames speed(int speed, {required EffectEntry current}) => [
    [_byte(speed), 0x00, 0x00, 0x03],
  ];
}

// ---------------------------------------------------------------------------
// Detection
// ---------------------------------------------------------------------------

/// Advertised-name prefixes for each family, uppercase.
const _elkPrefixes = {
  'ELK-BLEDDM': ElkVariant.bleddm,
  'ELK-BULB': ElkVariant.bulb,
  'ELK-': ElkVariant.standard,
  'MELK': ElkVariant.melk,
  'XSL-': ElkVariant.standard,
  'LED LIGHT STRIP': ElkVariant.standard,
  'LEDBLE-': ElkVariant.ledble,
  'LED-': ElkVariant.ledble,
  'JACKYLED': ElkVariant.ledble,
};

ElkVariant _elkVariantFor(String upperName) {
  for (final entry in _elkPrefixes.entries) {
    if (upperName.startsWith(entry.key)) return entry.value;
  }
  return ElkVariant.standard;
}

bool _isSp110e(String upper) =>
    RegExp(r'^SP1\d\dE').hasMatch(upper) || upper.startsWith('SP105E');

/// Whether a scan result looks like a supported light, judged by name and any
/// advertised 16-bit service UUIDs.
bool looksLikeLight(String name, Iterable<String> advertisedServices) {
  final upper = name.toUpperCase();
  if (upper.contains('LED') ||
      upper.startsWith('ELK') ||
      upper.startsWith('MELK') ||
      upper.startsWith('TRIONES') ||
      upper.startsWith('XSL-') ||
      _isSp110e(upper)) {
    return true;
  }
  final services = advertisedServices.map((s) => s.toLowerCase());
  return services.any(
    (s) =>
        s.contains('fff0') ||
        s.contains('ffd5') ||
        s.contains('ffe5') ||
        s.startsWith('0000ffe0'),
  );
}

/// Best guess from the advertised name alone, shown before connecting.
LightFamily guessFamily(String name) {
  final upper = name.toUpperCase();
  if (upper.startsWith('LEDDMX')) return LightFamily.leddmx;
  if (_isSp110e(upper)) return LightFamily.sp110e;
  if (upper.startsWith('TRIONES')) return LightFamily.triones;
  for (final prefix in _elkPrefixes.keys) {
    if (upper.startsWith(prefix)) return LightFamily.elk;
  }
  return LightFamily.leddmx;
}

/// Picks a driver after GATT discovery. [characteristics] are lowercase
/// 128-bit UUID strings the light exposes. [override] forces a family.
LightDriver resolveDriver({
  required String name,
  required Set<String> characteristics,
  required ProtocolOptions leddmxOptions,
  LightFamily? override,
}) {
  final upper = name.toUpperCase();
  LightDriver forFamily(LightFamily f) => switch (f) {
    LightFamily.leddmx => LeddmxDriver(leddmxOptions),
    LightFamily.elk => ElkDriver(_elkVariantFor(upper)),
    LightFamily.triones => const TrionesDriver(),
    LightFamily.sp110e => const Sp110eDriver(),
  };
  if (override != null) return forFamily(override);

  bool has(String short) => characteristics.contains(_uuid16(short));
  if (has('fff3')) return ElkDriver(_elkVariantFor(upper));
  if (has('ffd9') || has('ffe9')) return const TrionesDriver();
  if (has('ffe1')) {
    if (upper.startsWith('LEDDMX')) return LeddmxDriver(leddmxOptions);
    if (_isSp110e(upper)) return const Sp110eDriver();
    final guess = guessFamily(name);
    if (guess == LightFamily.elk) return ElkDriver(_elkVariantFor(upper));
    return LeddmxDriver(leddmxOptions);
  }
  return forFamily(guessFamily(name));
}
