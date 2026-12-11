---
title: Align navigation, settings, canteen and Dualis with Material 3 on Android
date: 2026-12-11
type: ui-fix
---

# Problem

The older pages mixed custom drawer rows, fixed-width tables and legacy theme
overrides with newer Material controls. The four main sections were hidden
behind a drawer, while Dualis used a bottom bar for its two views. The canteen
page could lose a visible menu after a failed refresh, keep cached meals
hidden behind a slow request, and animate old and new rows together. On narrow phones the Dualis summary
could overflow at larger font sizes. New semester choices could also stay
hidden until the selection changed.

# Solution

- Generate light and dark color roles from the system accent on Android 12
  and newer (`com.fariszr.dualmate/theme` channel), falling back to DualMate
  red on older versions. Keep the timetable background neutral so event colors
  retain their contrast.
- Replace the drawer with a bottom navigation bar on phones and a navigation
  rail from 600dp. Back from another section returns to Schedule. Settings
  opens its own route and leaves the active destination selected.
- Show Dualis Overview and Exams as swipeable tabs.
- Group related settings in connected rows. The color mode picker applies a
  choice immediately. About keeps the version, privacy policy and licenses
  together in a scrollable sheet.
- Keep canteen filters outside the day pager. Changing a filter preserves the
  selected day. Confirming a location still uses the existing location service.
- Keep the current canteen menu visible while it refreshes or after a refresh
  fails, and use one transition for the first load. Replace the "Go back"
  button with a day menu and previous/next buttons. The timetable's week
  header uses the same `PeriodButtons` pair.
- Show onboarding steps in a scrolling area above a fixed action bar. Back
  returns to the previous step. Dates uses direct filter controls, and DH-Mine
  dates are rows in which long names wrap.
- Stack the two GPA values when space is limited. Show credit progress only
  when the total is known. Build result rows lazily and use the exam grade
  state for pending, passed and failed labels. Listen for both the selected
  semester and the view model's `semesterNames` notification.

# Verification

Run `flutter test` for English and German layout, selection, refresh, loading
and navigation coverage. Run `scripts/run_cold_navigation_perf_suite.sh` on
Android to exercise cold launches, section navigation and long lists. The
harness targets the canteen page view by key because the filter row also
scrolls horizontally.
