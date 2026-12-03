---
title: Harden Android background storage and Dualis sessions
category: runtime-errors
date: 2026-12-02
features: [dualis, android-background, sentry]
---

- Dualis shares one renewal across concurrent requests. A cancelled request
  stops waiting independently. Renewal expires after 45 seconds so later
  requests can retry. A response from a superseded session is treated as
  cancelled. Logout clears local authentication even when the server refuses
  to revoke the session.
- SQLite open and transaction entry retry transient busy errors with four
  delays totalling 750 ms. A failed transaction callback rolls back without
  replaying its work.
- The Android SharedPreferences dependency supports registration from multiple
  Flutter engines, including the engine that runs background workers.
- Local release builds report to the Sentry QA environment by default.
  An explicit `SENTRY_ENVIRONMENT` takes precedence.
