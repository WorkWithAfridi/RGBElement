# RGB Element

RGB Element is a Flutter companion for budget Bluetooth LED strips and bulbs. It started with the LEDDMX controller protocol and now also speaks the ELK-BLEDOM/MELK, Triones/LEDBLE, and SP110E families. It turns the findings from a reverse-engineering project into a friendlier mobile controller, with explicit color controls, one-time device setup, and a place to save reusable lighting looks.

The app is under active development. It is configured for Android and iOS; Bluetooth behavior can vary between controller firmware revisions and should be checked with the target hardware.

![RGB Element cover: Effects, Control and Lights screens beside the RGB Element mark](assets/cover.png)

## Screenshots

Captured on an Android phone running the 1.1.0 release build, connected to an LEDDMX-03 strip.

| Control | Effects | Lights |
|---|---|---|
| <img src="assets/screenshots/control.png" alt="Control screen with the color ring, light status and power button" width="240" /> | <img src="assets/screenshots/effects.png" alt="Effects screen with search, category filters, speed and the effect grid" width="240" /> | <img src="assets/screenshots/lights.png" alt="Lights screen with a connected light card and nearby scan" width="240" /> |

| Studio | Settings | Light appearance |
|---|---|---|
| <img src="assets/screenshots/studio.png" alt="Studio screen with four saved looks" width="240" /> | <img src="assets/screenshots/settings.png" alt="Settings with appearance, supported controllers and LEDDMX firmware options" width="240" /> | <img src="assets/screenshots/control-light.png" alt="Control screen in the light appearance" width="240" /> |

Play Store artwork (phone screenshots and the 1024×500 feature graphic) lives in [`assets/store/`](assets/store) and is generated from these captures by [`tool/generate_store_art.py`](tool/generate_store_art.py).

## What it does

- Guides first-time users through Bluetooth permission, device discovery, and connection.
- Connects up to six lights at once. Controls reach every connected light with **Use in Control and Effects** switched on; each light also has its own power button, rename, blink-to-identify, protocol choice, and forget.
- Detects the controller protocol from the advertised name and GATT services, with a per-light manual override.
- Remembers every saved light and reconnects on launch, on resume, and (twice, with back-off) after an unexpected drop.
- Provides power, hue, color intensity, brightness, white temperature, effect, effect speed, and sound-reactive controls.
- Includes a searchable catalog of 211 built-in effect labels. Names are firmware-dependent hints, not guaranteed descriptions for every strip.
- Saves favorite colors and named looks containing color, brightness, speed, effect, and temperature.
- Includes a color-tour demo, recent activity, dark/light appearance, sleep timer, and firmware compatibility options.
- Uses the ZORA black-and-white design system (Manrope and Inter, light and dark themes), so the only color on screen is the color of your lights.

## Supported controllers

| Family | Typical names / vendor apps | GATT write | Notes |
|---|---|---|---|
| LEDDMX | `LEDDMX-…` · LED LAMP | `FFE1` | 211 effects, warmth, mic mode; firmware byte options in Settings |
| ELK-BLEDOM | `ELK-BLEDOM`, `ELK-BLEDDM`, `ELK-BULB`, `MELK-…`, `XSL-`, `LEDBLE-02` · duoCo Strip, Lotus Lantern | `FFF3` (`FFE1` for LEDBLE-branded) | Per-variant power/brightness/effect bytes, MELK handshake, effects 135–156 |
| Triones | `Triones-…`, `LEDBLE-…` on `FFE9` · HappyLighting | `FFD9` / `FFE9` | No native dimming (color is scaled); status readback of power and color |
| SP110E | `SP110E`, `SP105E` | `FFE1` | Modes 1–121 |

Except for Triones, these controllers do not provide dependable state readback, so the app reflects the commands it sends. Effect names are firmware-dependent hints.

## Get started

### Requirements

- Flutter and Dart versions compatible with the constraints in [`pubspec.yaml`](pubspec.yaml).
- Android Studio or Xcode for the corresponding platform build.
- A Bluetooth-capable phone and a powered controller from one of the supported families.

### Run on a device

```sh
flutter pub get
flutter run
```

On first launch, choose **Find my light**, select your controller from the nearby list, and wait for the connection confirmation. Add more lights later from the **Lights** tab. Keep the controller powered and nearby. Close the vendor LED app before connecting because these controllers generally allow only one Bluetooth central at a time. Bluetooth permissions are requested when discovery starts.

To build a local Android debug APK:

```sh
flutter build apk --debug
```

To build a signed release bundle for Google Play:

```sh
flutter build appbundle --release
```

Release signing reads `key.properties` from `RGBELEMENT_KEY_PROPERTIES`, `android/key.properties`, or a `signing-keys-backup/rgbelement-signing/` folder next to the repository's parent directory. Without one, the release build falls back to debug signing. Keystores and `key.properties` are git-ignored.

BLE discovery and control require a physical device. A simulator cannot stand in for the strip's Bluetooth connection.

## Project map

| Path | Responsibility |
|---|---|
| [`lib/main.dart`](lib/main.dart) | Onboarding, app shell, control screens, effects, studio, and settings UI |
| [`lib/state/app_state.dart`](lib/state/app_state.dart) | BLE scan/connect lifecycle, reconnect behavior, commands, and preferences |
| [`lib/protocol/leddmx_protocol.dart`](lib/protocol/leddmx_protocol.dart) | LEDDMX frame and command builders |
| [`lib/protocol/light_drivers.dart`](lib/protocol/light_drivers.dart) | Per-family drivers, effect codes, and protocol detection |
| [`lib/models/saved_light.dart`](lib/models/saved_light.dart) | Saved lights (name, protocol override, inclusion) |
| [`lib/theme/`](lib/theme) | ZORA tokens and Material theme adapter |
| [`tool/generate_branding.py`](tool/generate_branding.py) | Regenerates launcher, splash, and Play icon artwork |
| [`tool/generate_store_art.py`](tool/generate_store_art.py) | Composes Play screenshots, feature graphic, and the README cover |
| [`docs/play-store/`](docs/play-store) | Privacy policy, listing copy, release checklist, release notes |
| [`lib/data/pattern_catalog.dart`](lib/data/pattern_catalog.dart) | Built-in effect labels |
| [`lib/models/light_scene.dart`](lib/models/light_scene.dart) | Saved-look model and serialization |
| [`flutter_native_splash.yaml`](flutter_native_splash.yaml) | Native splash-screen generation settings |

## R&D case study: from LED LAMP to RGB Element

The project began with a low-cost strip controlled by the Android app **LED LAMP** (`com.ledlamp`). The original investigation combined BLE advertisements, GATT inspection, command experiments, public protocol references, and a comparison with the vendor app. The result was a protocol model that could be implemented in a mobile app without relying on the vendor UI.

### Investigation and findings

1. **Established the transport.** USB powers the strip; the investigated unit exposes no USB serial controller. Control is over Bluetooth Low Energy.
2. **Found the device without pairing.** An active scan saw `LEDDMX-03-CDA0` (advertised manufacturer ID `0x0642`). The device did not need—and did not support—Bluetooth bonding. Its advertisement did not include service UUIDs.
3. **Mapped the GATT control channel.** The tested family uses service `FFE0` and writable characteristic `FFE1`. Writes are sent without a response.
4. **Decoded the command framing.** Control messages are fixed nine-byte frames starting with `0x7B` and ending with `0xBF`; using the more familiar `0x7E`/`0xEF` framing silently fails.
5. **Cross-checked firmware differences.** Public LEDDMX references, the vendor app, and tests on the LEDDMX-03 family reveal variation in frame padding, power bytes, and the fourth color data byte. RGB Element exposes the known variants in Settings instead of assuming every controller is identical.
6. **Identified platform limits.** On the original Windows host, BLE connection and service discovery could succeed while characteristic enumeration failed for this controller. Other BLE devices worked on that host. This isolated a controller/Windows-stack compatibility issue; the mobile app uses the phone's BLE stack instead.

The vendor LED LAMP 4.3.7 APK was also inspected with JADX. Its BLE code connects without bonding and starts service discovery after the GATT connection. Different code paths emit both `7B FF` and `7B 04` frames; the LEDDMX-03 RGB paths also use both `00` and `FF` for the fourth color data byte. That evidence explains why RGB Element keeps frame style and color-byte choices configurable rather than baking in a single combination.

The R&D notes describe one investigated controller and firmware family. They should not be read as a guarantee that every product sold under an LEDDMX name has identical behavior.

### Command frame

The standard frame is:

```text
7B FF <command> <data 1> <data 2> <data 3> <data 4> <data 5> BF
```

Unused data bytes are padded with `FF`. RGB Element also supports `04` in place of the standard `FF` frame byte for controllers that expect the alternate form.

| Function | Command | Data / notes |
|---|---:|---|
| Brightness | `01` | Percentage `0–100` plus an adjustment byte (`percentage × 32 / 100`) |
| Effect speed | `02` | Percentage `0–100`; higher values are faster |
| Built-in effect | `03` | Index `0–210`; `0` is Off |
| Power | `04` | Investigated LEDDMX-03: `01` on / `00` off; some older units use `03` / `02` |
| RGB color | `07` | Red, green, blue, and a firmware-dependent data byte (`00` or `FF`) |
| White temperature | `09` | Percentage `0–100` plus adjustment byte |
| Sound-reactive mode | `0B` | `00` off; nonzero enables a mode |

Brightness is internally quantized to roughly 32 levels on the investigated controller, so the effective output may change in visible steps even though the app accepts a 0–100 value. Effect labels also differ between firmware variants. Custom patterns documented for some LEDDMX-00 units did not work on the tested LEDDMX-03 unit, so they are not presented as a supported feature.

## Connection and troubleshooting

- Keep only one controller app connected to the strip at a time; disconnect LED LAMP or another BLE client before using RGB Element.
- If the light does not appear, make sure it is powered, nearby, and advertising. Some controllers stop advertising after repeated failed connections; unplugging USB power for about 10 seconds can reset them.
- If a connection succeeds but commands have no effect, try the **Frame style**, **Power command**, and **Color byte 7** options in Settings. Change one option at a time.
- A saved device is remembered by its Bluetooth identifier. Operating-system Bluetooth permission, force-stop behavior, or radio-state changes can prevent automatic reconnect; use **Reconnect** on the Lights screen when needed.
- Except on Triones controllers, the app cannot confirm the strip's actual power, color, or effect state because those protocols have no reliable state readback.

## Licensing note

RGB Element's own code is released under the [MIT License](LICENSE). Third-party packages and fonts keep their own licenses.

The app uses [`flutter_blue_plus`](https://pub.dev/packages/flutter_blue_plus) 2.3.15 with `License.nonprofit`. Its bundled license (v1.6) is free for personal use, registered nonprofits, and accredited education, and requires a paid commercial license for any for-profit use, including by individuals. A free, ad-free app published by an individual fits personal use; adding ads, paid features, or publishing through a company does not. The package also sends a small build-time license ping (package name, app name and version; no user data).

## Research references

- [LEDDMX-00 reference implementation and effect list](https://github.com/user154lt/LEDDMX-00)
- [LED Control for Mac protocol notes](https://github.com/Pbharathwajan/led-control-mac/blob/main/docs/PROTOCOL.md)
- [LEDDMX BLE Home Assistant integration](https://github.com/PUMPKIN97-svg/leddmx-ble-homeassistant)
- [LED LAMP on Google Play](https://play.google.com/store/apps/details?id=com.ledlamp)
- [ELK-BLEDOM / MELK models and command bytes (dave-code-ruiz/elkbledom)](https://github.com/dave-code-ruiz/elkbledom)
- [Triones protocol (madhead/saberlight)](https://github.com/madhead/saberlight/blob/master/protocols/Triones/protocol.md) and [ha-triones](https://github.com/sysofwan/ha-triones)
- [SP110E driver (roslovets/SP110E)](https://github.com/roslovets/SP110E)
