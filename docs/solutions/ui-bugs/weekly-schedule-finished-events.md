---
title: Distinguish finished events in the weekly schedule
date: 2026-12-14
problem_type: ui_bug
module: Weekly schedule
component: ScheduleEntryWidget
severity: minor
tags: [flutter, schedule, material-3, contrast]
---

## Symptom

After the rounded grid replaced the past-time overlay, a finished class looked
identical to a later class of the same type.

## Fix

Use the same clock as the current-time line in both the static and animated
week layouts. When the clock reaches an event's end time, blend 20% black
into its usual fill. Choose black or white text for the resulting color.
Ongoing events retain their original fill until they end.

Keep this decision outside cached week geometry so the existing minute update
can refresh cards. The grid, tap targets and reminder actions stay unchanged.

## Regression coverage

The schedule widget tests advance a fixed clock through a class boundary and
into the next week. They check both layouts and themes, taps on finished cards,
and a minimum title contrast of 4.5:1 for every finished event type.
