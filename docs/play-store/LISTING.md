# Google Play listing draft

**App name (30):** RGB Element: LED Strip Control

**Short description (80):** Control Bluetooth LED strips. Colors, effects and many lights at once.

**Full description:**

RGB Element is a clean, ad-free controller for budget Bluetooth LED strips and bulbs.

• Works with common controllers: LEDDMX (LED LAMP), ELK-BLEDOM and MELK (duoCo Strip, Lotus Lantern), Triones and LEDBLE (HappyLighting), and SP110E pixel controllers. RGB Element detects the protocol automatically, and you can pick one manually if a light needs it.
• Connect several lights at once and control them together, or leave a light out of controls.
• Color wheel, color richness, brightness, white warmth, built-in effects and effect speed.
• Save looks that bring back color, brightness and effect in one tap.
• Sleep timer, favorite colors, blink-to-identify, and automatic reconnect.
• Light and dark themes. No account, no ads, no tracking.

Features depend on your controller's firmware. Effect names are hints and can differ between models. RGB Element is an independent app and is not affiliated with any controller maker.

**Category:** Tools (or House & Home) · **Contains ads:** No · **In-app purchases:** No

## Graphics

| Asset | File |
|---|---|
| App icon 512×512 | `assets/branding/play_store_icon.png` |
| Feature graphic 1024×500 | `assets/branding/play_feature_graphic.png` |
| Phone screenshots | Capture from a device with a real light connected |

## Data safety form

- Data collected: **None**
- Data shared: **None**
- Data encrypted in transit: not applicable (no network transfer)
- Users can request deletion: data is local only; uninstalling removes it

## Release checklist

1. Create an upload key (keep it and its passwords backed up; losing it blocks updates):
   `keytool -genkey -v -keystore %USERPROFILE%\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`
2. Create `android/key.properties` (git-ignored) with `storePassword`, `keyPassword`, `keyAlias=upload`, `storeFile=<absolute path to the .jks>`.
3. Bump `version:` in `pubspec.yaml` and `appVersion` in `lib/main.dart`.
4. `flutter build appbundle --release` → upload `build/app/outputs/bundle/release/app-release.aab`.
5. Host `PRIVACY_POLICY.md` at a public URL (for example GitHub Pages) and add your contact email.
6. Review the FlutterBluePlus license (see README) before choosing a monetization model.
