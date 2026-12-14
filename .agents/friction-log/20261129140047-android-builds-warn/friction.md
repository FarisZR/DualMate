---
title: 'Android builds warn that DualMate still applies the Kotlin Gradle Plugin'
severity: 'minor'
issue: 'FarisZR/DualMate#156'
---

### Expected Behavior
Building the Android app should use the Gradle Kotlin integration supported by Flutter.

### Current Behavior
Flutter reports that the app and vendored dualmate_widget_bridge Android module use the legacy Kotlin Gradle Plugin. Current builds succeed, with a warning about future Flutter compatibility.

### Possible Solution
Migrate the app and vendored bridge to AGP built-in Kotlin when updating the Android build. Track upstream plugins separately.

### Minimal Reproducible Example
Run flutter build apk --debug --flavor localrelease with the repository Flutter SDK.

### Context
The warning appeared while building the Android database and widget refactor for emulator verification.
