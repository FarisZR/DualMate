---
title: Android builds and schedule test fixtures
date: 2026-12-14
type: bugfix
issues: [156, 158, 164, 174]
---

The app and widget bridge use Kotlin compiler options without declaring the
legacy plugin. Flutter still applies it for compatibility with upstream plugins.

Run one benchmark per device. The harness lets Flutter refresh plugins for
the profile build. A subsequent `flutter build apk --release --flavor localrelease`
regenerates the release plugin list without the integration test dependency.

Schedule tests derive timetable IDs from both type and value so two iCal
feeds survive setup. Using the type alone caused one to replace the other.
