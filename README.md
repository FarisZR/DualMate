<p align="center">
  <a href="https://dualmate.fariszr.com?utm_source=dualmate-github">
    <img src="assets/feature-image.webp" alt="DualMate feature image" />
  </a>
</p>

<h1 align="center">DualMate</h1>

<p align="center">
  <strong>Your DHBW day, one glance away.</strong>
</p>

<p align="center">
  DualMate brings your schedule, canteen menu, Dualis grades, important dates, useful links, and home-screen widgets into one modern student app.
</p>

<p align="center">
  <a href="https://play.google.com/store/apps/details?id=com.fariszr.dualmate">
    <img src="assets/GetItOnGooglePlay_Badge_Web_color_English.svg" height="120" alt="Get it on Google Play" />
  </a>
</p>

---

## Overview

DualMate is an unofficial companion app for DHBW students. It is built around the information students check every day: what is happening next, where to go, what is available in the canteen, which important dates are coming up, and whether new Dualis results are available.

The app is designed to feel fast, clean, and easy to glance at. Instead of jumping between different websites, portals, and PDFs, DualMate keeps the most relevant study information together in one place.


## Screenshots

<p align="center">
  <!-- Phone (light mode) screenshots -->
  <img src="screenshots/phone-light-schedule.png" alt="Phone - schedule (light)" width="200" />
  <img src="screenshots/phone-light-reminder-setup.png" alt="Phone - Reminder seutp (light)" width="200" />
  <img src="screenshots/phone-light-canteen.png" alt="Phone - canteen (light)" width="200" />
  <img src="screenshots/phone-light-dates.png" alt="Phone - dates (light)" width="200" />
  <img src="screenshots/phone-light-dualis.png" alt="Phone - dualis (light)" width="200" />
  <img src="screenshots/phone-light-exams.png" alt="Phone - exams (light)" width="200" />
</p>

<p align="center">
  <!-- Timetable customization, captured in German -->
  <img src="screenshots/phone-light-timetable-customization.png" alt="Stundenplan anpassen: Module aus mehreren Kursen kombinieren (hell)" width="250" />
  <img src="screenshots/phone-dark-timetable-customization.png" alt="Stundenplan anpassen: Hauptkurs und zusätzlichen Stundenplan auswählen (dunkel)" width="250" />
</p>

<p align="center">
  <img src="screenshots/tablet-light-timetable-customization.png" alt="Tablet: Module mehrerer Kurse zu einem Stundenplan kombinieren (Deutsch, hell)" width="380" />
  <img src="screenshots/tablet-dark-timetable-customization.png" alt="Tablet: Hauptkurs und zusätzlichen Stundenplan anpassen (Deutsch, dunkel)" width="380" />
</p>

German captures of timetable customization are also available in the
[Play Store screenshot project](store-assets/play-store-screenshots/README.md),
including ready-to-upload German slides for
[phones](store-assets/play-store-screenshots/exports/de/timetable-customization.png)
and [tablets](store-assets/play-store-screenshots/exports/de/timetable-customization-tablet.png).

<p align="center">
  <!-- Tablet (dark mode) screenshots -->
  <img src="screenshots/tablet-schedule.jpg" alt="Tablet - schedule (dark)" width="760" />
  <img src="screenshots/tablet-reminder-setup.jpg" alt="Tablet - Reminder setup (dark)" width="380" />
  <img src="screenshots/tablet-canteen.jpg" alt="Tablet - canteen (dark)" width="380" />
  <img src="screenshots/tablet-dates.jpg" alt="Tablet - dates (dark)" width="380" />
  <img src="screenshots/tablet-dualis.jpg" alt="Tablet - dualis (dark)" width="380" />
  <img src="screenshots/tablet-exams.jpg" alt="Tablet - exams (dark)" width="380" />
  
</p>


## Core features

### Schedule

DualMate gives you a clear weekly schedule that is easy to use during a busy university day.

- Browse your week and move between weeks quickly.
- See lectures, rooms, lecturers, online classes, exams, public holidays, and special events in one overview.
- Open schedule entries for more details.
- Combine selected modules from multiple classes and sources into one timetable.
- Keep using cached schedule data when the network is unreliable.
- Get local notifications for the next day and for schedule changes.
- Use schedule sources such as Rapla, Dualis, and iCal calendars.

### Canteen

The canteen page helps you decide where and what to eat without leaving the app.

- View daily menus for your selected canteen.
- Switch between supported DHBW canteen locations.
- See meal names, categories, prices, notes, and allergens when available.
- Filter meals, including vegetarian, vegan, and no-pork options.
- Jump back to today when browsing other days.

Supported canteen locations include DHBW Karlsruhe, DHBW CAS / Heilbronn, DHBW Mannheim, DHBW Mosbach, DHBW Stuttgart, DHBW Ravensburg, DHBW Villingen-Schwenningen, DHBW Lörrach, DHBW Horb, DHBW Heidenheim, and DHBW Friedrichshafen.

### Dates

The Dates page keeps upcoming study-related events visible, not buried in a separate portal.

- See upcoming public holidays, exams, test weeks, and special events.
- Focus on future dates, past dates, or both.
- Use important events from your Rapla schedule.
- Use DHmine date information where available.
- Open date details when you need more context.

### Dualis integration

DualMate integrates with Dualis so your grades and exam results are always close by.

- View modules, exams, credits, grades, and pass status directly in the app.
- Keep an overview of your study progress without repeatedly opening Dualis in the browser.
- Save your Dualis login locally if you want the app to refresh your results automatically.

### Home-screen widgets

DualMate includes modern widgets for the information you want to see without opening the app.

- Schedule widget: shows upcoming classes and important schedule entries directly on your home screen.
- Canteen widget: shows the current canteen menu at a glance.
- Widgets are designed to fit into a modern Android home screen and stay useful throughout the day.

<p align="center">
  <img src="android/app/src/main/res/drawable-nodpi/schedule_now_widget_preview.png" width="360" alt="DualMate schedule widget preview" />
  <img src="android/app/src/main/res/drawable-nodpi/canteen_today_widget_preview.png" width="360" alt="DualMate canteen widget preview" />
</p>

## Multiple locations and sources

DualMate is no longer limited to a single location or one fixed source of data. Depending on what your DHBW location provides, you can use the app with different schedule sources and canteen locations.

The app currently supports schedule setup through Rapla, Dualis, and iCal calendars. Canteen support covers several DHBW locations, so the app can be useful outside a single campus setup.

## Unofficial app

DualMate is an independent student project and is not an official DHBW app. The displayed data comes from the sources you configure or select in the app, so availability and correctness can depend on those external services.

DualMate was developed by FarisZR and is based on the original work of Benedikt Kolb.

## Development validation

DualMate is a Flutter project. The repository root is not a Gradle project root,
so Android CLI project inspection must target the nested `android/` directory.

From the repository root, use:

```sh
flutter pub get
flutter build apk --debug
android describe --project_dir=android
android run --apks=build/app/outputs/flutter-apk/app-debug.apk --device=<serial>
```

For Dart changes, check only the files touched by the change:

```sh
dart format --output=none --set-exit-if-changed path/to/touched_file.dart
```

See the [Android CLI validation](docs/solutions/developer-experience/android-cli-flutter-validation-20260819.md)
and [Dart formatter normalization](docs/solutions/developer-experience/dart-formatter-dualis-tests-20260819.md)
notes for the repository-specific rationale.

## Feedback

Found a bug, missing location, broken schedule source, or feature idea? Open an issue on GitHub:

[github.com/FarisZR/DualMate/issues](https://github.com/FarisZR/DualMate/issues)

## License

The DualMate app source code is licensed under the [GNU Affero General Public License v3.0](LICENSE).

The app license excludes the [marketing website](website/) and DualMate branding wherever it appears in this repository, including the name, logos, app icons, and related brand artwork. All rights in those materials are reserved by their respective owners. Third-party materials retain their own licenses. Forks may replace the branding with their own.
