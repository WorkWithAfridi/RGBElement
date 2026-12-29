import 'package:flutter_test/flutter_test.dart';
import 'package:rgbelement/data/pattern_catalog.dart';
import 'package:rgbelement/models/light_scene.dart';
import 'package:rgbelement/models/saved_light.dart';
import 'package:rgbelement/protocol/leddmx_protocol.dart';
import 'package:rgbelement/protocol/light_drivers.dart';

String hex(List<int> b) =>
    b.map((v) => v.toRadixString(16).padLeft(2, '0')).join(' ');

Set<String> chars(List<String> short) =>
    short.map((s) => '0000$s-0000-1000-8000-00805f9b34fb').toSet();

void main() {
  const options = ProtocolOptions();

  group('LEDDMX', () {
    const d = LeddmxDriver(options);
    test('power and color frames', () {
      expect(hex(d.power(true).single), '7b ff 04 01 ff ff ff ff bf');
      expect(
        hex(d.color(0x112233, brightness: 50).single),
        '7b ff 07 11 22 33 00 ff bf',
      );
    });
    test('solid-color effect turns pattern off and resends color', () {
      final frames = d.effect(
        d.effects.first,
        speed: 50,
        rgb: 0xff0000,
        brightness: 100,
      );
      expect(hex(frames[0]), '7b ff 03 00 ff ff ff ff bf');
      expect(hex(frames[1]), '7b ff 07 ff 00 00 00 ff bf');
    });
    test('catalog keeps all 211 firmware patterns', () {
      expect(leddmxEffects.length, patternNames.length);
      expect(leddmxEffects[5].code, 5);
    });
  });

  group('ELK-BLEDOM', () {
    test('standard variant bytes match elkbledom models.json', () {
      const d = ElkDriver(ElkVariant.standard);
      expect(hex(d.power(true).single), '7e 00 04 f0 00 01 ff 00 ef');
      expect(hex(d.power(false).single), '7e 00 04 00 00 00 ff 00 ef');
      expect(
        hex(d.color(0x0a0b0c, brightness: 100).single),
        '7e 00 05 03 0a 0b 0c 00 ef',
      );
      expect(
        hex(d.brightness(40, rgb: 0).single),
        '7e 00 01 28 ff 00 ff 00 ef',
      );
      expect(hex(d.temperature(30).single), '7e 00 05 02 1e 46 00 00 ef');
      final fx = d.effect(elkEffects[1], speed: 60, rgb: 0, brightness: 100);
      expect(hex(fx[0]), '7e 00 03 87 03 00 00 00 ef');
      expect(hex(fx[1]), '7e 00 02 3c 00 00 00 00 ef');
    });
    test('MELK handshake and power', () {
      const d = ElkDriver(ElkVariant.melk);
      expect(d.handshake.map(hex), ['7e 07 83', '7e 04 04']);
      expect(hex(d.power(true).single), '7e 00 04 01 00 00 00 00 ef');
      expect(hex(d.temperature(30).single), '7e 06 05 02 1e 46 ff 08 ef');
    });
    test('BLEDDM uses 04 power/brightness bytes and a settle delay', () {
      const d = ElkDriver(ElkVariant.bleddm);
      expect(hex(d.power(true).single), '7e 04 04 f0 00 01 ff 00 ef');
      expect(
        hex(d.brightness(100, rgb: 0).single),
        '7e 04 01 64 ff 00 ff 00 ef',
      );
      expect(d.frameGap.inMilliseconds, 300);
    });
  });

  group('Triones', () {
    const d = TrionesDriver();
    test('power, color and white-free color frames', () {
      expect(hex(d.power(true).single), 'cc 23 33');
      expect(hex(d.power(false).single), 'cc 24 33');
      expect(
        hex(d.color(0xff8000, brightness: 100).single),
        '56 ff 80 00 00 f0 aa',
      );
    });
    test('brightness scales the color because there is no dimming command', () {
      expect(
        hex(d.brightness(50, rgb: 0xff0000).single),
        '56 80 00 00 00 f0 aa',
      );
    });
    test('speed maps 0–100 onto 0x1f (slow) … 0x01 (fast)', () {
      expect(TrionesDriver.speedByte(0), 0x1f);
      expect(TrionesDriver.speedByte(100), 0x01);
      final fx = d.effect(
        trionesEffects[1],
        speed: 100,
        rgb: 0,
        brightness: 100,
      );
      expect(hex(fx.single), 'bb 25 01 44');
    });
    test('parses the 12-byte status reply', () {
      final r = d.parseStatus([
        0x66,
        0x15,
        0x23,
        0x41,
        0x20,
        0x00,
        0xff,
        0x00,
        0x00,
        0x00,
        0x06,
        0x99,
      ])!;
      expect(r.isOn, isTrue);
      expect(r.color, 0xff0000);
      expect(d.parseStatus([0x66, 0x00]), isNull);
    });
  });

  group('SP110E', () {
    const d = Sp110eDriver();
    test('4-byte frames with command last', () {
      expect(hex(d.power(true).single), '00 00 00 aa');
      expect(hex(d.power(false).single), '00 00 00 ab');
      expect(hex(d.color(0x010203, brightness: 100).single), '01 02 03 1e');
      expect(hex(d.brightness(100, rgb: 0).single), 'ff 00 00 2a');
      final fx = d.effect(sp110eEffects[3], speed: 0, rgb: 0, brightness: 100);
      expect(hex(fx[0]), '03 00 00 2c');
      expect(hex(fx[1]), '00 00 00 03');
    });
  });

  group('detection', () {
    LightFamily resolve(String name, List<String> c, [LightFamily? o]) =>
        resolveDriver(
          name: name,
          characteristics: chars(c),
          leddmxOptions: options,
          override: o,
        ).family;

    test('GATT characteristics decide the family', () {
      expect(resolve('LEDDMX-03-CDA0', ['ffe1']), LightFamily.leddmx);
      expect(resolve('ELK-BLEDOM', ['fff3', 'fff4']), LightFamily.elk);
      expect(resolve('Triones-1234', ['ffd9', 'ffd4']), LightFamily.triones);
      expect(resolve('LEDBLE-9A', ['ffe9', 'ffe4']), LightFamily.triones);
      expect(resolve('SP110E', ['ffe1']), LightFamily.sp110e);
      expect(resolve('LEDBLE-02', ['ffe1']), LightFamily.elk);
    });
    test('manual override wins', () {
      expect(
        resolve('ELK-BLEDOM', ['fff3'], LightFamily.leddmx),
        LightFamily.leddmx,
      );
    });
    test('ELK variants by name', () {
      final d = resolveDriver(
        name: 'MELK-OA10',
        characteristics: chars(['fff3']),
        leddmxOptions: options,
      );
      expect(d.label, 'MELK');
    });
    test('scan filter accepts known names and advertised services', () {
      expect(looksLikeLight('ELK-BLEDOM', const []), isTrue);
      expect(looksLikeLight('MELK-OF10', const []), isTrue);
      expect(looksLikeLight('Triones-ABC', const []), isTrue);
      expect(looksLikeLight('SP110E', const []), isTrue);
      expect(
        looksLikeLight('Mystery', ['0000fff0-0000-1000-8000-00805f9b34fb']),
        isTrue,
      );
      expect(looksLikeLight('Headphones', const []), isFalse);
    });
  });

  group('persistence', () {
    test('saved lights round-trip', () {
      final raw = SavedLight.encodeAll([
        SavedLight(
          id: 'AA',
          name: 'Desk',
          override: LightFamily.elk,
          included: false,
        ),
      ]);
      final back = SavedLight.decodeAll(raw).single;
      expect(back.name, 'Desk');
      expect(back.override, LightFamily.elk);
      expect(back.included, isFalse);
    });
    test('scenes from 1.0 default to the LEDDMX catalog', () {
      final scene = LightScene.decodeAll(
        '[{"id":"1","name":"Old","color":1,"brightness":2,"speed":3,"pattern":4,"temperature":5}]',
      ).single;
      expect(scene.family, 'leddmx');
    });
  });
}
