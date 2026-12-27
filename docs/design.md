# Design rules

On Android the app should feel like native Material 3 and get out of the way.

## Colours

- Android 14+ uses the phone's own colour roles. Android 12 and 13 build them from the system palettes. Older versions use DualMate red.
- Event colours in the timetable are fixed, so they stay readable with any wallpaper. Titles keep a contrast of at least 4.5:1.
- Classes are red, exams amber, special events blue and holidays gray, in Schedule, Dates and the widget. Outside of classes, red means an error.
- Finished classes, and the elapsed part of a running one, are shaded 20% black.

| Surface | Colour role |
| --- | --- |
| Page and app bar, also while scrolling | `surface` |
| Cards | `surfaceContainer` |
| Schedule page and app bar | `surfaceContainer` |
| Schedule hour cells | `surface` |
| Bottom sheet | `surfaceContainerLow` |
| Card inside a sheet | `surfaceContainerHigh` |

The current-time line is `onSurface`.

## Navigation and layout

- Phones have a bottom bar. Windows from 600dp wide have a navigation rail.
- Android Back returns to Schedule before it leaves the app.
- Phones are locked to portrait. Larger screens rotate freely. The lock reads the size of the real display, because `MediaQuery` can be letterboxed.
- Read the window size from `MediaQuery` with a `BuildContext`, so the layout follows when a foldable opens or closes.
- Each section has one app bar. Schedule and Canteen build their own and take the shared actions from `MainBarScope`.

## Components

- Open sheets with `showAppSheet`. Pickers apply on tap, without a confirm button.
- Use `ExpressiveRefresh` for pull to refresh. `onRefresh` returns whether it worked and must not finish before the network did, because the haptics depend on it.
- Keep the old content visible while refreshing and after a failure. `RefreshFailedBanner` stays until a refresh succeeds. A page without content explains the failure in place.
- Class names in the timetable take as few lines as possible. They wrap at any letter and are never hyphenated.
- Respect reduced motion and large text. Check both languages, German is usually longer.
- Ask for a permission when the student turns on the feature that needs it, never at launch.

## Pitfalls

- `DualisSliverContentTransition` fades when its `contentKey` changes. Key it by what is shown. A result object is new after every refresh.
- A `PageView` whose list of pages shrinks below the current page never reports the new page. Canteen has to jump.
- An `AnimatedSwitcher` finishes while its section is hidden. Start transitions once `TickerMode` is active.
- Pass `fillColor` to transitions from the `animations` package. Their default ignores the app's theme.
- After closing a dialog, open the next one with the page's context. The dialog's own context is gone.

## iOS

The iOS app uses SwiftUI in a UIKit scene. A single Flutter engine runs the Dart services without a Flutter view. Only the Android entry point builds the Material app. Keep data selection and refresh policy in the shared Dart view models. The iOS adapter in `lib/native/ios` publishes snapshots over the `com.fariszr.dualmate/campus` channel and handles actions. Keep the Swift types in `ios/Runner/CampusModels.swift` in sync.

- Schedule, Canteen, Dates and Grades each have a navigation stack. Settings opens from the gear in Schedule. Use SwiftUI’s adaptive tabs on iOS 18 and later, with native tab items on iOS 17. Use standard tabs, toolbar buttons, menus, forms and sheets. On iOS 26 these get Liquid Glass from the system. Leave the backgrounds of the bars alone.
- Schedule opens on the weekly timetable. Fit all teaching days side by side, with one time axis. Swipe or use the arrows to change weeks, and use Today to return. At accessibility text sizes, show the same week as a list so the full titles remain readable.
- Add SwiftUI strings in both `ios/Runner/en.lproj` and `ios/Runner/de.lproj`. The app and widgets share the translations. Campus names and menu entries come from the sources.
- UI state belongs to the scene. Credentials stay in Keychain and configured URLs never return in snapshots.
