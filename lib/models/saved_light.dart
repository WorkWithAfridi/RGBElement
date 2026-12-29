import 'dart:convert';

import '../protocol/light_drivers.dart';

/// A light the user has paired with RGB Element.
class SavedLight {
  SavedLight({
    required this.id,
    required this.name,
    this.override,
    this.included = true,
    this.lastFamily,
  });

  /// Platform Bluetooth identifier (MAC on Android).
  final String id;
  String name;

  /// Protocol forced by the user; `null` means detect automatically.
  LightFamily? override;

  /// Whether controls on the Control and Effects tabs reach this light.
  bool included;

  /// Family detected on the last successful connection.
  LightFamily? lastFamily;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'override': override?.name,
    'included': included,
    'lastFamily': lastFamily?.name,
  };

  factory SavedLight.fromJson(Map<String, Object?> json) => SavedLight(
    id: json['id']! as String,
    name: (json['name'] as String?) ?? 'RGB light',
    override: LightFamily.byName(json['override'] as String?),
    included: (json['included'] as bool?) ?? true,
    lastFamily: LightFamily.byName(json['lastFamily'] as String?),
  );

  static String encodeAll(Iterable<SavedLight> lights) =>
      jsonEncode(lights.map((l) => l.toJson()).toList());

  static List<SavedLight> decodeAll(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => SavedLight.fromJson(e as Map<String, Object?>))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
