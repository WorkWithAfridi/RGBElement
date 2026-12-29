# Release notes

## 1.1.0 (build 2) — first public release

### Google Play "What's new" (en-US, under 500 characters)

```text
<en-US>
Welcome to RGB Element, a calm controller for Bluetooth LED strips and bulbs.
• Control several lights at once, each with its own power, name and blink-to-identify
• Works with LEDDMX, ELK-BLEDOM, MELK, Triones, LEDBLE and SP110E controllers
• Color ring, brightness, effects with speed, and one-tap saved looks
• Lights reconnect automatically when you open the app
• New black-and-white design with light and dark themes
</en-US>
```

### Full changelog

**Lights and compatibility**
- Connect up to six lights at the same time. Fixes the bug where connecting a second light dropped the first.
- New protocol drivers: ELK-BLEDOM / MELK (duoCo Strip, Lotus Lantern), Triones / LEDBLE (HappyLighting) and SP110E / SP105E, alongside LEDDMX.
- Protocol detection from GATT services and device name, with a per-light manual override.
- Per-light power, rename, blink to identify, disconnect and forget; choose which lights Control and Effects reach.
- Saved lights reconnect on launch and on resume, with automatic retry after an unexpected drop.
- "Show all Bluetooth devices" for controllers with unusual names.
- Effect catalog follows the connected controller family.

**Design**
- Adopted the ZORA black-and-white design system: Manrope and Inter type, grayscale UI, consistent page headers and 20 dp page margins.
- New minimal launcher icon and splash: three overlapping discs that mix to white.

**Release**
- Signed release builds; Play listing copy, privacy policy (no data collected) and store artwork.

### Known limits
- ELK-BLEDOM, Triones and SP110E support follows public protocol research and has not yet been tested on every hardware revision.
- Except on Triones, controllers do not report their state, so the app shows the last command it sent.
