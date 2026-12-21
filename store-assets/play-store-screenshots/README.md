# Play Store screenshot project

This directory is the canonical, git-tracked source for DualMate's Google Play marketing screenshots. The editor itself is **not vendored** here.

## Editor

The project uses the fork at `FZR-forks/app-store-screenshots`, pinned by `setup.sh` to commit:

`640f888c6e116a3e9adfc4d45a4897123b397650`

That fork adds generic support needed by this project: arbitrary movable image elements, per-device orientation/Connected settings, and project-defined custom themes.

## Reopen the project

From this directory:

1. Install Bun, then run `./setup.sh`.
2. Enter `.editor/`.
3. Start the editor with `bun dev --hostname 0.0.0.0 --port 3000`.
4. Open port 3000 in a browser. Edits auto-save through the symlink to the tracked `app-store-screenshots.json` in this directory.

`.editor/` is disposable and ignored by git. Re-run `setup.sh` whenever the pinned editor revision changes or a clean editor is desired.

## Canonical state

`app-store-screenshots.json` contains one combined project:

- Android phone: portrait, Connected canvas, German + English copy.
- Android 10-inch tablet: landscape, Isolated canvas, German + English copy.
- Eight slides per device, including timetable customization.
- The `dualmate` theme is project-defined in `customThemes`; do not hard-code DualMate branding into the editor fork.

The setup script stages existing repository screenshots and the app icon into the editor. Widget preview images are intentionally stored under `assets/widgets/` because this deck uses the exact previews from DualMate commit `5a8a010f8ab62b8d8f9c510ae1998492cca32e9d`, rather than whatever happens to be current in the Android resources.

## Timetable customization (German)

The phone deck's second slide, “Deine Kurse. Dein Stundenplan.”, uses the real
German app capture at `screenshots/phone-light-timetable-customization.png`.
Its English variant has a separate English capture; `{locale}` resolves to the
appropriate image when exporting. The German dark capture is available at
`screenshots/phone-dark-timetable-customization.png`, and both appear in the
repository README. These source images are captured at the phone's native size;
use the editor's 1080 × 1920 phone export for the Play Store.

The ready-to-upload German slide is
[`exports/de/timetable-customization.png`](exports/de/timetable-customization.png)
(1080 × 1920, opaque 24-bit PNG). It was exported from the editor in Chromium;
the fully opaque alpha channel was removed losslessly to match Google's format
requirements. The existing seven slides retain their positions and copy.

The tablet deck also includes the localized customization slide. Its German
sources are `screenshots/tablet-light-timetable-customization.png` and
`screenshots/tablet-dark-timetable-customization.png`, captured on the Huawei
MRDI_W09 at 2800 × 1840 in landscape. The English variant uses its own capture.
The ready-to-upload tablet slide is
[`exports/de/timetable-customization-tablet.png`](exports/de/timetable-customization-tablet.png)
(2560 × 1600, opaque 24-bit PNG), matching the existing landscape tablet deck.
The new frame's saved dimensions fit the tablet's native screenshot aspect
ratio, keeping the Save action visible without cropping the app screen.

## Updating editor functionality

Do not edit generated files inside `.editor/` as the source of truth. If the editor needs a reusable feature, change `FZR-forks/app-store-screenshots`, push it, update `EDITOR_REVISION` in `setup.sh`, rebuild the disposable editor, and verify the existing JSON still renders correctly.

For screenshot-design rules and project workflow, use `.agents/skills/app-store-screenshots/SKILL.md`.

## Current Android redesign exports

Use `exports/redesign/{de,en}/` for the December 2026 redesign. Each language has eight numbered images per device group. The phone deck uses the project's near-white background, red accent, bundled Nunito font and orbit decoration. The large-screen decks show the full app without captions. The older editor slides and exports above remain available for reference.

| Play group | PNG size |
| --- | --- |
| Phone | 1080 × 1920 |
| 7-inch tablet | 1920 × 1080 |
| 10-inch tablet | 2560 × 1440 |
| Foldable | 1680 × 1680 inner, 2048 × 1536 wide inner, 960 × 1536 outer |

The phone sources are full Android display captures with offline sample data. Capture the system status bar and gesture navigation together with the app, since Flutter widget captures omit both. The exporter fits the entire display inside the bezel using its original aspect ratio. Large-screen captures use Flutter viewports sized for each layout. The captures use DualMate’s built-in light palette with the red seed color. The sample timetable shows the week of 11 January 2027, including a lab, a tutorial, an online session and an exam. Course names, grades and menus are sample records and retain their source language.

The phone slide order, labels, headlines and notes come from `slidesByDevice.android` in `app-store-screenshots.json`. The widget slide uses the pinned widget previews. The closing overview includes the detail and exam captures.

The editor does not have a foldable deck. The separate exporter reads the project theme and expects a folder of app captures named `<locale>-<viewport>-<screen>.png`. Viewports are `phone`, `mini`, `tablet`, `square`, `wide` and `cover`. The page list in the exporter specifies the screen names and foldable viewport per slide.

With no argument, the exporter rebuilds only the phone deck, website screenshots and social previews from the tracked phone captures in `assets/redesign/`. The uncaptioned tablet and foldable exports are themselves the full-resolution screens. For a fresh capture set, supply the directory explicitly.

From the repository root with website dependencies installed, run the following to rebuild the Play PNGs and localized website screenshots, then validate the files.

```sh
node store-assets/play-store-screenshots/export-redesign.cjs build/redesign-input
node store-assets/play-store-screenshots/check-exports.mjs
```
