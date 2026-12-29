# Project status
Track current objective, completed and verified work (with commands or evidence), in-progress slices, open risks, blocking questions and next tasks. Update after each meaningful milestone.

## 2026-12-29 · ZORA migration

- **Done:** ZORA skill installed (`.agents/skills/zora-studio`, `.claude/skills/zora-studio`), project kit seeded, Dart tokens generated, theme adapter added, all screens migrated.
- **Verified:** `flutter analyze` reports no issues. Debug APK built and run on the Pixel 10 Pro emulator. Light and dark captures of every tab were inspected.
- **Not verified:** A connected light (BLE states: connected pill, power on, device row selected), the onboarding flow on a fresh install, 200% font scaling, TalkBack pass, and iOS rendering. The native splash and launcher icons need `dart run flutter_native_splash:create` and `dart run flutter_launcher_icons` to pick up the new background color.
- **Next:** Consider regrayscaling the launcher and splash artwork if the brand should follow ZORA too. Add widget tests (the repo has none).

## 2026-12-29 · 1.1.0 (build 2)

- **Verified:** 17 unit tests for driver bytes, detection, and persistence; `flutter analyze` clean; ZORA audit clean; release `.aab` builds; emulator capture of Lights, Effects, Settings, Control and the launcher icon.
- **Not verified:** any real BLE connection in this version (the emulator has no Bluetooth), connecting several lights at once on hardware, and every non-LEDDMX family.
- **Before Play:** create the upload key plus `android/key.properties`, host the privacy policy with a contact email, capture store screenshots with real lights.
