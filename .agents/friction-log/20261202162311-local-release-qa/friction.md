---
title: 'Local release QA errors appear in the Sentry production environment'
severity: 'minor'
issue: 'FarisZR/DualMate#165'
---

## Expected Behavior

An environment filter identifies errors from manual release-mode QA runs separately from distributed releases.

## Current Behavior

Local Android release builds default to the Sentry production environment when SENTRY_ENVIRONMENT is unset. The December 1 dogfood audit and its retest sent seven deliberate fixture-failure events into the same environment as handset reports.

## Possible Solution

Give manual QA release builds a dedicated Sentry environment using the existing SENTRY_ENVIRONMENT Dart define.

## Minimal Reproducible Example

Build localrelease without SENTRY_ENVIRONMENT, then trigger a reported error on an emulator. Sentry shows it under production with the SDK-derived release name.

## Context

Attributing audit errors required matching device and release metadata against fixture-server timestamps. The production environment filter alone included both local and distributed builds.
