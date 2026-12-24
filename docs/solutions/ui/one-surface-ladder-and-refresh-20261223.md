---
title: One set of shades, one refresh and one failure notice across the app
date: 2026-12-23
type: ui-fix
module: Common UI
tags: [material-3, color, refresh, errors]
---

# Problem

Each section had its own shades, pull to refresh and way to report a failure.
Dates reported a refresh as done before the network answered.

# Rules

| Role | Color |
| --- | --- |
| Page and app bar, also while scrolling | `surface` |
| Cards | `surfaceContainer` |
| Schedule page and app bar, hour cells (like Google Calendar) | `surfaceContainer`, `surface` |
| Bottom sheet, card inside it | `surfaceContainerLow`, `surfaceContainerHigh` |

- Exams are amber in Schedule and in Dates. Red stays for classes and errors.
- The current-time line is `onSurface`, without an outline, like in Google
  Calendar.
- `ExpressiveRefresh.onRefresh` returns whether the refresh succeeded and must
  not complete before the network did. The haptics depend on it.
- `RefreshFailedBanner` sits above the content and stays until a refresh
  succeeds. A page without content explains the failure in place.
- Open sheets with `showAppSheet`. Pickers apply on tap.
- Class names wrap at any letter. Hyphenating needs more lines.

# Pitfalls

- `DualisSliverContentTransition` fades when its `contentKey` changes. Key it by
  what is shown. A result object is new after every refresh.
- A `PageView` whose list of pages shrinks below the current page never reports
  the new page. Canteen has to jump.
