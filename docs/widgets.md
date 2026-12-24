# Home screen widgets

The schedule and canteen widgets are native Kotlin. They read the app's database directly and never use the network.

## Behaviour

- Both show the next 14 days in a scrolling list. Today is always first, even when it is empty. Other empty days are left out.
- If reading fails, the widget keeps the rows it has. It must not claim that there are no classes.
- The schedule widget shows every class. Marker events such as exam weeks come first in a day.
- The canteen widget shows the main meals and counts the rest as "+N".
- Hidden classes are hidden in the widget too. The rule is written in Dart and in Kotlin on purpose, and a test checks that both agree.
- Tapping a row opens that day in the app.

## Updating

- The app refreshes widgets through `third_party/dualmate_widget_bridge`. It is a plugin so that it also works from the background job, where there is no activity.
- A failed widget refresh must not fail the timetable update.
- Resizing has to reload the list (`onAppWidgetOptionsChanged`).
- Keep database work off the main thread in `onUpdate`. Use `goAsync()`.

## Pitfalls

- `RemoteViews` supports few view types. Anything else shows "Problem loading widget".
- Make one parent view per row clickable. Clickable children swallow the tap.
- When the app is already running, it has to read the tapped day again on resume.
- The previews in the widget picker are screenshots of the real widgets. Samsung doesn't show `previewLayout` reliably. Take new ones when the widgets change.
