---
title: DualMate Android dogfood audit
date: 2026-12-01
app_version: 2.3.0+20300
platform: Android 16
---

# DualMate Android dogfood audit

The findings describe the original audit. Linked captures marked “after fix” document the subsequent Android checks.

Six high-priority failures can hide classes, show the wrong week, or leave first-time users with a broken schedule. The closest match to the reported month-ahead issue occurred on a live Rapla timetable. Five quick Next taps moved the calendar grid into January while the app kept November as its active week. The mismatch survived waiting, pull-to-refresh, another arrow tap, a swipe, and switching sections.

The app stayed responsive to navigation during a controlled slow calendar request. I found no DualMate process crash or Android application-not-responding event during this pass. The week getting stuck and Back exiting the app both reproduced as user-visible failures.

## P1 · Fix before the next release

### 1. Rapid week navigation can leave the schedule on two different weeks

**Reproduce on the tablet with a populated Rapla source.** Cold-launch to the current week and tap the right week arrow five times about 280 ms apart. On Dec 1 the grid reached Jan 4–8, while the header kept Nov 30–Dec 6. The Current week shortcut was absent. Pull-to-refresh and leaving and returning to Schedule kept the mismatch. Subsequent arrow and swipe gestures moved the grid further into January while the header remained on November. Relaunching returned the app to a consistent current week.

**Impact and fix.** The date the student sees in the grid can diverge from the date used for loading and refresh. Commit the final pager position once navigation settles, including interrupted arrow animations. Drive the header, selected week, Current week shortcut, and refresh target from that committed date. Cover both rapid arrows and alternating arrows and swipes. [Fixed navigation recording](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-rapid-week-taps.mp4) · [Pager commit](../../lib/schedule/ui/weeklyschedule/weekly_schedule_page.dart#L643) · [Refresh uses the model's date range](../../lib/schedule/ui/viewmodels/weekly_schedule_view_model.dart#L565)

### 2. An uncached week stays blank after the connection comes back

**Reproduce on the phone with a populated iCal feed.** Enable airplane mode, open an uncached week with a known class, and wait for “No connection!” Disable airplane mode without leaving the week. The banner disappeared and the grid stayed blank. The request log showed no new fetch during the roughly 13 seconds between reconnecting and the next observation. A downward pull starting at the week header then fetched the class.

**Impact and fix.** A student who enters a tunnel or switches Wi-Fi networks can be left looking at an apparently empty timetable. Keep a persistent failed or stale state with a visible Retry action. Retry the visible week when connectivity becomes usable, with debouncing so flapping connections do not queue requests. Preserve any cached classes. [Automatic recovery after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-auto-retry-recovered.png) · [Resume handler](../../lib/schedule/ui/weeklyschedule/weekly_schedule_page.dart#L85)

### 3. A broken additional calendar can hide classes from a healthy main calendar

**Reproduce on the phone.** Configure two sources and open a week neither has cached. Have the main iCal feed return a complete calendar with the week's class. Have the additional feed close its socket before returning headers. The main feed responded successfully while the week stayed blank. Repeating with an HTTP 503 from the additional feed displayed the healthy main class and an incomplete-schedule notice.

**Impact and fix.** One add-on can make a student's main timetable look empty. Handle network and parse outcomes independently for each source. Show fresh results from responding sources and keep last-known data for failing ones. Only treat a source's missing entries as removals after a complete fetch from that source. Retry the failed sources without marking incomplete windows fresh. [Partial outage after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-extra-source-drop.png) · [Outage recording after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-extra-source-drop.mp4) · [Combined query](../../lib/schedule/service/combined_schedule_source.dart#L30) · [Fallback and cache protection](../../lib/schedule/business/schedule_provider.dart#L207)

### 4. iCal onboarding accepts an invalid link and blames the connection

**Reproduce in a fresh Android user profile.** Select iCal Calendar on the first setup screen. Enter `not-a-calendar`. Next enables. Continue, skip the optional Dualis step, select a canteen, and finish. The Schedule opens blank and briefly says “No connection!” although the emulator is online.

**Impact and fix.** A typo or an incomplete paste leaves a student hunting for a Wi-Fi issue. Reuse the timetable editor's scheme and host validation, with explicit support for any calendar-link schemes the product accepts. Handle an intentionally skipped source separately. Show an actionable link error at setup and on the Schedule screen when the stored source cannot be opened. [Invalid link blocked in editor after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/editor-invalid-ical.png) · [Source validation](../../lib/schedule/service/ical/ical_schedule_source.dart#L92)

### 5. iCal silently drops recurring occurrences and all-day events

**Reproduce with the audit feed as the main timetable.** The Dec 2 recurring class has a weekly recurrence rule with 12 occurrences. It appears in the first week. Five weeks later, the Jan 5 one-off class is visible but the Jan 6 occurrence of the recurring class is missing. The Dec 3 all-day workshop is absent from the first week and the module list.

**Impact and fix.** A supported feed can import successfully while omitting classes or workshops. Parse standard date-only events and expand recurring events within the requested date range, including exceptions. Surface a partial-import state if an event cannot be interpreted. Verify absolute UTC events in a non-UTC timezone as part of the same parser work. The UTC and `TZID` handling is a source-review lead and was outside the emulator reproduction. [Feed](../../test/schedule/service/ical/file_resources/qa_audit.ics) · [Current week after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-current-week-with-qa-feed.png) · [Five weeks later after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-five-weeks-recurring.png) · [iCal parser](../../lib/schedule/service/ical/ical_parser.dart#L17) · [iCalendar standard](https://www.rfc-editor.org/rfc/rfc5545)

### 6. The weekly grid hides Sunday, even when a selected class is scheduled

**Reproduce with the audit feed.** Import the Dec 5 Saturday lab and Dec 6 Sunday lab. Confirm both classes are selected in Customize timetable. The Dec 6 date is in the week header's range. The grid stops on Saturday and the Sunday lab is missing.

**Impact and fix.** A real Sunday entry is inaccessible from the week's calendar. Extend the visible range to the last day with an included event, including Sunday. Test Sunday-only weeks as well as weeks with both weekend days. [Current week after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-current-week-with-qa-feed.png) · [Fixture](../../test/schedule/service/ical/file_resources/qa_audit.ics) · [Display range](../../lib/schedule/ui/viewmodels/weekly_schedule_view_model.dart#L211)

## P2 · Usability and recovery

| Finding | How it affects a student and what to change | Evidence |
| --- | --- | --- |
| An added timetable saves with zero classes | Add an iCal timetable and immediately save. The import preview finds classes, but all start unchecked and the grid stays empty. This is the current selection default. Explain the effect at the save action and offer a way to include the imported modules in one step. | [Save confirmation after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/no-classes-selected-dialog.png) · [Selection default](../../lib/schedule/ui/customization/timetable_customization_page.dart#L592) |
| The incomplete-schedule browser action does nothing for iCal | Trigger a failed iCal response and tap **View in browser** while the warning is visible. The same warning and app stay on screen. Offer a Retry action and only show a browser action when it has a valid destination. | [Outage recording after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-extra-source-drop.mp4) · [Action handler](../../lib/schedule/ui/weeklyschedule/weekly_schedule_page.dart#L101) |
| Android Back exits from the open navigation drawer | Open the hamburger menu on the phone and invoke Android Back. It returns to the launcher. Back should dismiss the drawer first. Reopening the app requires getting past the startup reminder prompt again when permission is missing. | [Drawer Back after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/phone-back-closes-drawer.mp4) · [Phone Scaffold](../../lib/ui/main_page.dart#L184) |
| Week arrows have no accessible names | Android exposes two unnamed buttons on Schedule. Add localized Previous week and Next week labels and verify them in Android's accessibility hierarchy. | [Arrow widgets](../../lib/schedule/ui/weeklyschedule/weekly_schedule_page.dart#L956) · [Android accessibility guidance](https://developer.android.com/guide/topics/ui/accessibility/apps#describe-each-ui-element) |
| Large text breaks the timetable on the foldable cover | Set Android font size to extra-extra-extra-large and open a populated schedule while folded. From 10:00 onward, the last digit of the hour wraps onto a second line. Class names split midword and overlap events are hard to decipher. Size the time gutter from the scaled labels, and provide a readable compact alternative for dense schedules. | [Fold cover after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/fold-cover-largest-text.png) · [Hour axis](../../lib/schedule/ui/weeklyschedule/weekly_schedule_page.dart#L1402) |
| **Later** puts the exact-alarm prompt back on the next launch | With exact-alarm permission off, choose Later and relaunch. The same modal blocks access to Schedule again. Prompt when a student enables reminders or uses a widget, and give Later a meaningful deferral. | [Launch policy](../../lib/common/ui/app_launch_dialogs.dart#L7) · [Later action](../../lib/common/ui/exact_alarm_permission_dialog.dart#L53) |
| The Canteen hides part of the allergen list | At Stuttgart Mensa Central on Dec 1, the bowl card shows `Kr · Ei · En · So · …`. Tapping the card does nothing. Keep the compact summary and provide a details view with the complete list and a code legend where available. | [Meal-details layout after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/tablet-meal-details-sheet.png) · [Notes rendering](../../lib/canteen/ui/widgets/meal_card.dart#L122) |
| A Canteen filter can make an open canteen look closed | At Stuttgart Mensa Central on Dec 1, select Vegan. The screen says “No menu available for this day.” Switching back to All meals immediately restores the menu. Show a no-matches message with an action to clear the filter. | [Empty-state copy](../../lib/canteen/ui/canteen_page.dart#L991) |
| Dualis submits blank credentials with a generic error | On the Dualis login screen, tap Login with both fields empty. “Failed to login” appears under Password. Mark each missing field and place focus on the first required field. | [Field validation after fix](https://gist.githubusercontent.com/FarisZR/6e09b88d6c4360ef6c567dde8335e58c/raw/df7fd6cdf3dc5961f92e05fc85103600b2208c22/dualis-empty-login.png) · [Login form](../../lib/dualis/ui/widgets/login_form_widget.dart#L191) |

## Coverage and limits

- **Build and devices.** Local Android release, DualMate 2.3.0 (20300). Tested on Android 16 phone, tablet, and foldable emulators. Used a separate Android guest for first-run setup, a live Rapla timetable and Karlsruhe and Stuttgart canteen data, a synthetic iCal feed, and the built-in Dualis demo account. The initial additional-calendar screenshots came from the earlier installed 2.3.0 phone build. The release preserves that configuration and uses the same default selection policy in source.
- **Schedule stress.** Exercised rapid arrows and swipes, moving several months ahead, returning to the current week, changing sources, hiding a class, and pulling to refresh. A healthy connection automatically loaded a known class in an uncached March week. Under an 18-second source delay, the app still opened the menu. The loading state was easy to miss and appears as a thin line.
- **Other flows.** Opened Dates and an exam detail, used the preinstalled schedule widget to open Schedule, exercised class reminder configuration and rejection of a zero-minute lead time, switched canteen location and applied filters, and used demo Dualis to load Overview and Exams and log out. Reminder delivery and canteen widget placement could not be finished because the automation driver failed in the Android guest and launcher. The foldable remains in the temporary Android guest profile. Authenticated production Dualis, German localization, and physical-device frame pacing remain unverified. The cold-start performance harness was outside this report-only pass.
- **Verification.** Android event and crash logs showed no DualMate crash or ANR during the run. The targeted Flutter suites passed 165 tests and the full Flutter suite passed 691 tests. This was an exploratory pass, so the clean test run does not cover every reproduction above.

## Native UI assessment

The app reads as a native Android app. The tablet navigation pane, modal sheets, switches, and radio controls give it a consistent Android structure. System Back handling and two unnamed core controls are the main platform conformance failures observed. The scores below are limited to the tested surfaces.

| Dimension | Score | Evidence |
| --- | --- | --- |
| Accessibility | 2/4 | The week arrows lack names and the cover display breaks at large text. |
| Performance | 3/4 | Section navigation remained responsive through a slow fetch. Emulator interaction is the extent of this assessment. |
| Appearance and theming | 3/4 | Light first-run setup and dark core screens rendered. A full theme and contrast matrix remains untested. |
| Platform conformance | 2/4 | Native controls throughout the major flows. Android Back bypasses the open phone drawer. |
| Adaptivity | 2/4 | The tablet layout exposes major sections directly. The compact schedule grid loses readability with large text. |
| **Total** | **12/20** | **Significant work needed on the observed surfaces.** |

## Fix order

1. Make a single committed week control the grid and refresh, then add a persistent failure state and automatic reconnect retry.
2. Keep healthy timetable sources visible during partial outages. Make invalid links and incomplete imports actionable.
3. Fix timetable coverage for recurring, all-day and Sunday events, then address setup selection, Back behavior and accessibility.
