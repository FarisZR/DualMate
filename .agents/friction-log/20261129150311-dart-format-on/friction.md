---
title: 'dart format on a directory reformats many untouched files'
severity: 'minor'
issue: 'FarisZR/DualMate#157'
---

### Expected Behavior
Running `dart format` on a feature directory should only change files with real edits, because the checked-in Dart code already matches the formatter.

### Current Behavior
Many checked-in files under `lib/canteen`, `lib/schedule/service` and `test/common` are not formatted for the current Dart SDK style. Formatting a directory rewrites dozens of untouched files and buries the real change in noise.

### Possible Solution
Run `dart format .` once in a dedicated commit, and add a format check in CI.

### Minimal Reproducible Example
On a clean checkout, run `dart format lib/canteen test/common` and then `git status`.

### Context
Found while formatting a few edited persistence files during the database refactor. Only format specific files until the tree is formatted.
