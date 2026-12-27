---
title: 'screenshots/phone-*.png and tablet-*.jpg still show the pre-v3 Android design'
severity: 'minor'
---

## Expected Behavior
Images in `screenshots/` show the current app.

## Current Behavior
They date from June 2026, before the Material 3 redesign. An agent comparing the iOS port with Android judged it against the old design.

## Possible Solution
Delete the old images. The current ones are in `website/public/app`.

## Minimal Reproducible Example
Open `screenshots/phone-light-schedule.png` and `website/public/app/en/schedule.webp`.

## Context
Found while auditing the iOS design.
