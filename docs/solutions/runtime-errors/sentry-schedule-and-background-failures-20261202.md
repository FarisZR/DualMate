---
title: Handle calendar service failures and background SQLite contention
category: runtime-errors
date: 2026-12-02
features: [schedule, rapla, ical, dualis, android-background, sentry]
---

The Dec 1 audit deliberately returned HTTP 503s and dropped sockets from
test calendars. The schedule now retains cached classes when a source cannot
refresh. A dropped optional source is tracked as incomplete, and a known
failed HTTP response stays incomplete without generating a parser report.
Unexpected response formats still generate diagnostics.

- A Rapla weekly page can omit the year selector. The source supplies the
  requested Monday so the parser can recover dates when every returned day
  header matches the requested week. A yearless response with different or
  unrecognizable dates stays incomplete, so it cannot replace the cache.
- Dualis can return a failed HTTP response or a session timeout page during
  login. Check those before parsing the main page and publish the session only
  after its URLs have been parsed. Retry an authenticated request once after a
  rejected session. Treat a failed login or renewal as a service failure.
- Retry transient SQLite busy errors during database open and transaction
  entry. The four delays total 750 ms. Once a transaction callback starts,
  propagate its errors and let SQLite roll back without replaying the callback.
- Keep the Android SharedPreferences dependency on a version with Pigeon
  multi-engine registration support. Android background workers use a different
  Flutter engine from the UI.
- Local release builds default to the Sentry `qa` environment. An explicit
  `SENTRY_ENVIRONMENT` still takes precedence.

The historical schedule query reports retained their stack locations but
redacted the underlying failure messages. Unrecognized payloads and persistent
database errors remain reportable.
