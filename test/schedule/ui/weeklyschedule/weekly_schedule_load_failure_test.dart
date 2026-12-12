import 'package:dualmate/common/data/preferences/app_theme_enum.dart';
import 'package:dualmate/common/ui/colors.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../weekly_schedule_fixture.dart';

void main() {
  for (final clearBy in ['navigation', 'recovery', 'timeout']) {
    testWidgets('the schedule snackbar dismisses on $clearBy', (tester) async {
      final provider =
          TestScheduleProvider([classEntry(DateTime(2026, 12, 1), 'Math')])
            ..remoteDelay = Duration.zero
            ..online = true
            ..incomplete = true;
      final model = weeklyModel(provider);
      await tester.pumpWidget(weeklyTestApp(model));
      await tester.runAsync(model.refreshVisibleWeek);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);

      switch (clearBy) {
        case 'navigation':
          await tester.runAsync(
            () => model.openWeekContaining(DateTime(2026, 12, 7)),
          );
        case 'recovery':
          provider.incomplete = false;
          await tester.runAsync(model.refreshVisibleWeek);
        case 'timeout':
          await tester.pump(const Duration(seconds: 16));
      }
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      model.dispose();
    });
  }

  for (final (url, offersBrowser) in [
    (null, false),
    ('webcal://example.com/a.ics', false),
    ('https://rapla.example/week', true),
  ]) {
    testWidgets('incomplete schedule browser action for $url', (tester) async {
      final provider =
          TestScheduleProvider([classEntry(DateTime(2026, 12, 1), 'Math')])
            ..remoteDelay = Duration.zero
            ..online = true
            ..incomplete = true
            ..url = url;
      final model = weeklyModel(provider);
      await tester.pumpWidget(weeklyTestApp(model));
      await tester.runAsync(model.refreshVisibleWeek);
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text('View in browser'),
        offersBrowser ? findsOneWidget : findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      model.dispose();
    });
  }

  for (final mode in [AppTheme.Light, AppTheme.Dark]) {
    testWidgets('browser action matches Retry on the $mode snackbar', (
      tester,
    ) async {
      final provider = TestScheduleProvider([])
        ..remoteDelay = Duration.zero
        ..online = true
        ..incomplete = true
        ..url = 'https://rapla.example/week';
      final model = weeklyModel(provider);
      final theme = ColorPalettes.buildTheme(mode);
      await tester.pumpWidget(weeklyTestApp(model, theme: theme));
      await tester.runAsync(model.refreshVisibleWeek);
      await tester.pumpAndSettle();

      for (final label in ['View in browser', 'Retry']) {
        final action = find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(label),
        );
        final paragraph = tester.renderObject<RenderParagraph>(action);
        expect(paragraph.text.style?.color, theme.colorScheme.inversePrimary);
      }

      await tester.pumpWidget(const SizedBox.shrink());
      model.dispose();
    });
  }

  for (final (partial, noticeText) in [
    (false, "Couldn't load this week. Check your connection."),
    (true, 'Some classes may be missing.'),
  ]) {
    testWidgets(
      'an unsuccessful week explains itself and retries (partial: $partial)',
      (tester) async {
        final provider =
            TestScheduleProvider([classEntry(DateTime(2026, 12, 1), 'Math')])
              ..remoteDelay = Duration.zero
              ..online = partial
              ..incomplete = partial;
        final model = weeklyModel(provider);
        await tester.runAsync(() async {
          await model.openWeekContaining(DateTime(2026, 11, 30));
          await model.refreshVisibleWeek();
        });
        await tester.pumpWidget(weeklyTestApp(model));

        final notice = find.text(noticeText);
        expect(notice, findsOneWidget);
        expect(find.text('No connection!'), findsNothing);
        expect(find.text('Math'), partial ? findsOneWidget : findsNothing);

        provider
          ..online = true
          ..incomplete = false;
        await tester.tap(find.text('Retry'));
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();

        expect(notice, findsNothing);
        expect(find.text('Math'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        model.dispose();
      },
    );
  }
}
