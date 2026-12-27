# Building, releasing and measuring

## Local builds

- `flutter build apk --release --flavor localrelease` makes a release build signed with the debug key.
- Don't add `--no-pub` to a release build after running integration tests. The plugin list still contains the test plugin and the build fails.
- Flutter builds and tests rewrite the same generated files, so don't run them at the same time in one checkout.
- Debug builds can skip the setup:

  ```sh
  flutter run --dart-define=SKIP_ONBOARDING=true \
    --dart-define=RAPLA_URL=https://... \
    --dart-define=CANTEEN_LOCATION_ID=karlsruhe_erzbergerstrasse
  ```

- Calendar export is off by default. `--dart-define=DUALMATE_ENABLE_LOCAL_CALENDAR=true` turns on the feature and its permissions.
- The minimum is Android 8 (API 26), because `sentry_flutter` needs it.

## Release

1. Set the version in `pubspec.yaml`, `android/app/build.gradle` and `lib/common/application_constants.dart`. The build number is `major * 10000 + minor * 100 + patch`, so 3.0.0 is 30000.
2. Merge to `main` and wait for CI.
3. Run the performance check below.
4. Publish a GitHub release with the tag `vX.Y.Z` on `main`. The release workflow takes the version from the tag, runs the tests, attaches the APK and builds the Play Store bundle.
5. Download `dualmate-playstore-aab` from the workflow run within 7 days and upload it in the Play Console. The notes there may have up to 500 characters per language (en-US and de-DE).

Store screenshots are described in `store-assets/play-store-screenshots/README.md`.

## Performance check

```sh
PERF_RUNS=1 scripts/run_cold_navigation_perf_suite.sh
```

It installs a separate app (`com.fariszr.dualmate.perf`) with offline sample data, so it doesn't touch the real one. The results are in `build/aggressive_cold_navigation/summary.md`.

- Run it once per batch of work: before a release, or after larger changes to startup, navigation, scrolling or animation.
- Compare with the last release on the same device. If it looks worse, do 3 runs of each and compare the medians. Then bisect the batch.
- On an emulator only compare UI-thread times. Raster times need a real phone.
- Run one suite per device at a time. It force-stops the app before each launch.
- Android's animation scales have to be 1.0.
- At 120 Hz a frame has 8.3 ms, not 16.7 ms.
- `ANDROID_SERIAL` picks the device. `PERF_TARGETS` measures one screen (`schedule`, `customization`, `canteen`, `dates`, `dualis`). `PERF_PROFILE_MODE=diagnostic` records a timeline to find the cause.

What has worked:

- Prepare, sort and format data before building, not in `build`.
- Build long lists lazily. Avoid `DataTable` and intrinsic sizes.
- Keep pages and cards mounted during an animation and only move them.
- Rebuild only what changed, and don't notify when the content is the same.
- Leave startup work to `InteractionIdleCoordinator`, which waits until the student stops scrolling or swiping.
- Nothing slow before `runApp`. It keeps the splash screen on.
- Add a `RepaintBoundary` only if a measurement improves. Extra layers slow down weak GPUs.

## Crash reports

Sentry is on in normal builds, in the project `fariszr/dualmate`. `localrelease` builds report as `qa`.

- Report errors through `reportException` or `AppDiagnostics`, not through Sentry directly.
- Never send grades, timetable content, calendar links, credentials or room names. `sentry_scrubber.dart` removes them, but don't rely on it for new data. Screenshots, session replay and user ids stay off.
- The scrubber must leave Sentry's own typed contexts alone, or performance data is dropped silently.
- A site being offline is expected and not reported (`ExpectedExternalFailure`). Parser errors are.

## iOS development

The iOS target supports iOS 17 and later. Build with Xcode 26 or later for the system Liquid Glass controls. The existing release workflow only publishes Android builds.

- On a Mac with Flutter and CocoaPods installed, use `flutter build ios --simulator --debug` and open `ios/Runner.xcworkspace`. For a physical device select a signing team for Runner and the widget extension, and enable the app group `group.com.fariszr.dualmate` on both. The old upstream app and its group have different identifiers and separate storage.
- On Linux with Flutter, isim and its Swift toolchain, run `scripts/preview_ios.sh`. The script runs the Dart services against a temporary SQLite database and renders each SwiftUI tab and the accessibility layout for Schedule from those snapshots in `build/ios-preview`. For UI-only iterations on the same day, `scripts/preview_ios.sh --reuse-data --device iphone17pro --dark` skips the Dart step. The previews use isim’s controls. They cannot exercise Flutter’s iOS engine, plugins or Apple’s final glass rendering. isim also stops drawing lists at the top edge of the tab bar and leaves a plain strip behind it, even for a stock `List`. On iOS the content continues underneath.
- Run `scripts/preview_ios.sh --reuse-data --test --device iphone17pro` for the SwiftUI walkthroughs on Linux. The tests replay Dart snapshots for the previous, current and next weeks and the menu filters. Other changes to the underlying data still require an integrated run. The generated project and XCTest screenshots stay in `build/ios-preview`.
- The manual iOS workflow uses an Apple simulator, a separate debug entry point in `integration_test/ios_preview.dart` and fake campus data. The tests switch between English and German, change weeks, open details and filter meals. Download the captures from the workflow run for visual review. Keep the screenshots and recordings out of git.
