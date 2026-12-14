---
title: 'An animated loader can starve Priority.idle in Schedule startup tests'
severity: 'minor'
issue: 'FarisZR/DualMate#168'
---

### Expected Behavior
Schedule should complete the first fetch with an animated loader on screen.

### Current Behavior
The weekly fetch was queued with Priority.idle and the loading animation prevented idle scheduling. The widget test kept spinning.

### Possible Solution
Start the request from the visibility-checked timer, without a second scheduling gate.

### Minimal Reproducible Example
Use the repeating ExpressiveLoadingIndicator during the initial fetch in SchedulePage while retaining the previous Priority.idle call. Run flutter test test/schedule/ui/schedule_page_test.dart.

### Context
Observed in the no-source scenario during the Material Expressive pass.
