---
title: One set of shades, one refresh and one failure notice across the app
date: 2026-12-23
type: ui-fix
module: Common UI
tags: [material-3, color, refresh, errors, accessibility]
---

# Problem

A design audit before 2.4.0 found that each section had its own answer to the
same question. Schedule used a darker canvas than the other pages and drew a
black grid on it. A scrolled app bar took the color of the cards below it while
the controls pinned under it kept the page color. Only Schedule had the
expressive pull to refresh. Dates reported a refresh as done before the network
answered, and a server that accepted a connection without answering kept a page
loading forever. Failures appeared as a snackbar, a red bar, a card or not at
all.

# Rules

## Shades

| Role | Color |
| --- | --- |
| Page background, app bar at rest | `surface` |
| Cards, schedule hour cells | `surfaceContainer` |
| App bar and pinned controls while content scrolls under them | `surfaceContainerHigh` |
| Unselected pinned buttons, text fields | `surfaceContainerHighest` |
| Bottom sheet, card inside it | `surfaceContainerLow`, `surfaceContainerHigh` |

- `ColorPalettes.headerColor` holds both app bar colors. Wrap controls pinned
  below the app bar in `ScrolledUnderSurface`, which listens to the same
  notifications as `AppBar`, so both change in the same frame.
- Wrap sibling pages of a pager in `HeaderScrollSync`. The header otherwise
  keeps the state of the page the student just left.
- Exams are amber in Schedule and in Dates. Red stays for classes and errors.
- The current-time line is `onSurface` with a dot on the left edge of the day,
  like in Google Calendar. A neutral color shows up on classes of every color
  and needs no outline.
- Past dates fade their card and use `onSurfaceVariant` for the text. An
  `Opacity` around the row drops small text below a contrast of 4.5:1.

## Refresh and loading

- Use `ExpressiveRefresh`. Its `onRefresh` returns whether the refresh
  succeeded and must not complete before the network did. The haptics depend
  on it.
- Loads the student did not ask for show the indicator after 220 ms, or at once
  on an empty page.
- `withHttpCancellation` aborts a request after 20 seconds. A timeout is a
  failure, a cancelled request is not.
- Keep the content on screen while it reloads, including the semester shown in
  Dualis.

## Failures

`RefreshFailedBanner` sits above the content, says whether saved data is shown
and stays until a refresh succeeds. A page without any content explains the
failure in place, with the same Retry.

## Sheets and pickers

Open sheets with `showAppSheet`. It provides the shape, drag handle and safe
areas. Pickers apply on tap and need no confirmation. Logging out of Dualis does
ask first, because the student has to type the password again.

## Class names in narrow columns

Class names wrap at any letter and the card padding stays minimal. Hyphenating
at syllables was tried and dropped: it leaves part of each line empty, so a name
needs more lines and takes longer to read.

# Pitfalls

- `CancellationToken` holds one callback. Sharing a token between concurrent
  requests leaves all but the last one impossible to cancel.
- The default `AnimatedSwitcher` transition is keyed by its child. A state that
  returns before the previous animation ended puts the same key in the stack
  twice and throws. Dualis hit this when a refresh failed at once.
- An unfilled chip still paints `ThemeData.canvasColor` below itself.
  `ScrolledUnderSurface` makes that color transparent for its controls.
- `DualisSliverContentTransition` fades when its `contentKey` changes. Key it by
  what is shown, such as the semester name. A result object is new after every
  refresh and makes the list blink.
- A `PageView` whose list of pages shrinks below the current page never reports
  the new page. Canteen has to jump instead of waiting for the swipe to end.

# Verification

`flutter test test/common/ui/widgets test/common/util/http_cancellation_test.dart`
covers the shared parts. On a device, scroll every section in light and dark
mode, pull to refresh with the server stopped, and repeat with 150% text in
German.
