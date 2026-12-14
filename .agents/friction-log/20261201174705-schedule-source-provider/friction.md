---
title: 'schedule_source_provider_test _configuration uses the source type as id'
severity: 'minor'
issue: 'FarisZR/DualMate#164'
---

## Expected Behavior

Two configured timetables in a test stay two sources.

## Current Behavior

_configuration() sets id: type.name, so two timetables of the same type collapse into one entry in setupScheduleSource and a test can pass for the wrong reason.

## Possible Solution

Let the helper take an explicit id or derive it from the value.

## Minimal Reproducible Example

_Timetables([_configuration(Ical, 'not-a-calendar'), _configuration(Ical, 'https://example.com/b.ics')]) sets up only the second source.

## Context

Found while testing that an invalid main timetable invalidates setup.
