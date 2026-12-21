---
title: Localized Play screenshots and campus coverage
date: 2026-12-21
tags: [website, google-play, localization, aeo]
---

The old listing and landing pages showed earlier navigation and shared app screens across languages. The site also left students guessing whether a listed canteen meant their timetable worked.

The [new decks](../../../store-assets/play-store-screenshots/README.md#current-android-redesign-exports) show the Android app with offline sample data in German and English. The landing pages use smaller localized WebP files. The campus table lists canteen support, while the FAQ explains the timetable source required for each setup. The visible FAQ supplies the structured answers.

Run `npm test` in the website directory to check the static HTML, schema, campus list, images and links. Run `node store-assets/play-store-screenshots/check-exports.mjs` from the repository root to verify Play assets.

[German screenshots](redesign/deck-de.png) · [English screenshots](redesign/deck-en.png) · [Landing page](redesign/site-de.png) · [Mobile campus list](redesign/campus-en.png) · [Website walkthrough](redesign/walkthrough.mp4)

After deployment, the audit can be repeated to measure changes in discovery. Search engine submissions, third-party listings and Play Console declarations are separate from publishing the site.
