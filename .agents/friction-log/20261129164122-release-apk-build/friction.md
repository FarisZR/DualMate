---
title: 'Release APK build fails after an integration-test profile build'
severity: 'minor'
issue: 'FarisZR/DualMate#158'
---

### Expected Behavior
`flutter build apk --release --flavor localrelease` should succeed directly after running an integration test (for example the cold-navigation harness) with `flutter drive --no-pub`.

### Current Behavior
The generated `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` still registers `dev.flutter.plugins.integration_test.IntegrationTestPlugin`. The release build then fails in `compileLocalreleaseReleaseJavaWithJavac` with `package dev.flutter.plugins.integration_test does not exist`.

### Possible Solution
Run `flutter pub get` (or build without `--no-pub`) before a release build. Mention it in the performance harness docs, or have the harness script regenerate the registrant afterwards.

### Minimal Reproducible Example
Run the cold-navigation `flutter drive --profile --no-pub ...` command, then `flutter build apk --release --no-pub --flavor localrelease`.

### Context
Hit while building a release APK for emulator verification after the cold-start performance runs.
