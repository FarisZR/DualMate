import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../weekly_schedule_fixture.dart';

void main() {
  testWidgets(
    'a queued schedule warning clears without dismissing another message',
    (tester) async {
      final provider =
          TestScheduleProvider([classEntry(DateTime(2026, 12, 1), 'Math')])
            ..remoteDelay = Duration.zero
            ..online = true
            ..incomplete = true;
      final model = weeklyModel(provider);
      await tester.pumpWidget(weeklyTestApp(model));
      final messenger = tester.state<ScaffoldMessengerState>(
        find.byType(ScaffoldMessenger),
      );
      messenger.showSnackBar(
        const SnackBar(content: Text('Other message'), persist: true),
      );
      await tester.pumpAndSettle();

      await tester.runAsync(model.refreshVisibleWeek);
      provider.incomplete = false;
      await tester.runAsync(model.refreshVisibleWeek);
      await tester.pumpAndSettle();
      expect(find.text('Other message'), findsOneWidget);

      messenger.removeCurrentSnackBar();
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      model.dispose();
    },
  );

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
