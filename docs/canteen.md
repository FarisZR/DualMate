# Canteen

## Sources

- Students pick their canteen during setup and can change it in Settings or from the Canteen app bar.
- Karlsruhe is read from the Studierendenwerk website (`CanteenScraper`, `CanteenParser`). It is addressed by ISO week number.
- All other canteens come from dhbw.app (`DhbwAppCanteenSource`). Its response covers a whole site, so it is kept for 5 minutes and shared between weeks.
- Both are parsed off the UI thread.

## Cache

- Meals are stored in the `canteen_meals` table, for the selected canteen only.
- Changing the canteen clears the meals and raises a revision in the same transaction. A response for an older revision is thrown away.
- A week is fresh for 2 hours. The next week is loaded ahead so students can swipe past Friday.
- The app and the widget read the same table.

## Page

- Only weekdays with a menu are shown. If there are none, the strip lists this week and the next.
- The menu stays visible while it refreshes or after a refresh failed.
- The filters (no pork, vegetarian, vegan) work on the loaded meals and need no network. Tapping an active one turns it off.
- Allergens open in the detail sheet, which keeps the list light. Karlsruhe and Stuttgart Central use different legends. Unknown codes are shown as they are.
- A note for the whole day, such as "Apfel oder Salat", is attached to every meal of that day.
- The vegetarian emoji is 🥗, because Android 8 can't display 🥬.

## When the menu is empty

1. Open the canteen's page in a browser and check that it has a menu.
2. For Karlsruhe, check that the week number and the selectors in `CanteenParser` still match the page.
3. Run `flutter test test/canteen`.
4. If only older phones fail, compare the site's certificate with the roots in `RaplaHttpOverrides`.

On iOS the menu uses the shared canteen view model. The first visit selects the nearest day with meals in the current week. Swiping the meals moves between weekdays, and the snapshot includes the previous and next week so Friday leads straight to Monday. The date strip keeps weekends available and the toolbar menu offers the same dietary filters. The location picker is also available in Settings.
