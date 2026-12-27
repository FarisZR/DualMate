---
title: 'isim cuts lists off at the tab bar, so previews show a white strip iOS does not have'
severity: 'minor'
---

## Expected Behavior
Local iOS previews show list content continuing under the floating tab bar, as on iOS 26.

## Current Behavior
isim 0.36.0 stops drawing the list at the top edge of the tab bar and leaves a plain strip behind it. The screenshots were mistaken for a design fault.

## Possible Solution
Judge the tab bar only on captures from the `ios.yml` workflow.

## Minimal Reproducible Example
Preview a `TabView` containing a `NavigationStack` with a plain `List` of 40 rows, using `ISIM_OS_VERSION=26`.

## Context
Found while auditing the iOS design.
