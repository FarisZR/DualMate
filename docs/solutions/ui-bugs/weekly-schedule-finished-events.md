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
week layouts. For an ongoing event, project the current minute onto the card rectangle
including its vertical insets. Two identical gradient stops give a sharp split
at the time line. Blend 20% black into the elapsed portion. Finished and
upcoming events each need only a solid fill.

The light class red and dark exam and special-event colors use slightly deeper
tones so one title color stays readable across both parts of the card.

Keep this decision outside cached week geometry so the existing minute update
can refresh cards. The grid, tap targets and reminder actions stay unchanged.

## Regression coverage

The schedule widget tests advance a fixed clock through a class boundary and
into the next week. They check both layouts and themes, taps on finished cards,
alignment with the time line, and a minimum title contrast of 4.5:1 on both
sides of every event type.
