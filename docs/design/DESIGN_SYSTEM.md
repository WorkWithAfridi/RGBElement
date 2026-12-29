# Project design system

Baseline: ZORA Design Skill 2.1.0. If installed locally, read `.agents/skills/zora-studio/references/design-system.md` from the project root. Use the [project token source](tokens.json) to generate platform tokens. Document an existing design authority here if the project already has one.

## Product identity and theme

RGB Element is a Flutter companion for LEDDMX Bluetooth LED strips (Android and iOS). Core workflows: first-run pairing, color/brightness control, effects, saved looks, and device reconnection. Supported themes: light and dark (in-app toggle on Settings).

- Token source: `docs/design/tokens.json` (ZORA 2.1.0 baseline, unmodified).
- Generated tokens: `lib/theme/studio_tokens.dart` (regenerate with `python .agents/skills/zora-studio/scripts/studio.py tokens --tokens docs/design/tokens.json --out lib/theme --format dart`; do not edit).
- Theme adapter: `lib/theme/zora_theme.dart`. It maps roles to an explicit Material 3 `ColorScheme` (no seed), component themes, a `ZoraColors` ThemeExtension (`context.zora`), and `ZoraText` type roles.
- Fonts: Manrope 500–800 and Inter 400–700 are bundled as static TTFs in `assets/fonts/` with their OFL licenses.
- Brand mark: `blur_on` glyph on the inverse primary fill (`_BrandMark` in `lib/main.dart`). Default to Manrope headings and Inter for body, controls, and data. Use black, white, and gray for all app-owned UI. Use explicit labels and glyphs for status, and shape or pattern for chart encodings. Keep media within its content surfaces. Select density by input mode and use calm motion for task flows.

## Product overrides

Record changed roles, applicable surfaces, rationale, fallback and contrast evidence in the [decision log](../agents/DECISIONS.md). Keep numerical values in the token source and preserve its grayscale palette declaration. Document platform-specific font resources, typography scaling and layouts here as they are adopted.

## Screen specifications and verification

Use the [screen template](SCREEN_SPEC_TEMPLATE.md) for changes that affect user flows or states. Record verified device and browser coverage in the [status log](../agents/STATUS.md).
