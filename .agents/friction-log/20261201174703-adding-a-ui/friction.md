---
title: 'Adding a UI string needs edits in three localization files'
severity: 'minor'
issue: 'FarisZR/DualMate#163'
---

## Expected Behavior

A new string is added in one place, and missing translations are caught at build or test time.

## Current Behavior

Each string needs a key in localization_strings_en.dart, the same key in localization_strings_de.dart, and a hand-written getter in localizations.dart. A missing entry only fails at runtime in _getValue.

## Possible Solution

Generate the getters (gen-l10n/ARB) or add a test that checks en/de keys and getters match.

## Minimal Reproducible Example

Add a getter to localizations.dart without the de key; tests still pass until the German UI renders it.

## Context

Fixing the 2026-12-01 dogfood audit added about 20 strings this way.
