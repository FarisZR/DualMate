---
title: 'Concurrent cold navigation suites on one emulator force-stop each other'
severity: 'minor'
issue: 'FarisZR/DualMate#174'
---

### Expected Behavior
A second benchmark targeting a busy emulator waits or reports the conflict.
### Current Behavior
Both suites force-stop com.fariszr.dualmate.perf and interrupt active journeys with DriverError, Service connection disposed.
### Possible Solution
Acquire a per-serial lock across worktrees.
### Minimal Reproducible Example
Start scripts/run_cold_navigation_perf_suite.sh from two worktrees using the same ANDROID_SERIAL.
### Context
Android 17 logs showed a force-stop during round 1 of a stress run.
