import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/schedule/business/schedule_provider.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../weekly_schedule_fixture.dart';

void main() {
  for (final (url, offersBrowser) in [
    (null, false),
    ('webcal://example.com/a.ics', false),
    ('https://rapla.example/week', true),
  ]) {
    testWidgets('incomplete schedule browser action for $url', (tester) async {
      final provider = _OfflineProvider()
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
        final provider = _OfflineProvider()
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

class _OfflineProvider implements ScheduleProvider {
  bool online = false;
  bool incomplete = false;
  String? url;

  @override
  Future<Schedule> getCachedSchedule(DateTime start, DateTime end) async =>
      Schedule();

  @override
  Future<DateTime?> getLastQueryTimeForWindow(DateTime s, DateTime e) async =>
      null;

  @override
  Future<ScheduleQueryResult> getUpdatedSchedule(
    DateTime start,
    DateTime end,
    CancellationToken cancellationToken, {
    ScheduleRefreshOrigin origin = ScheduleRefreshOrigin.userBrowsing,
  }) async {
    if (!online) throw ScheduleQueryFailedException(StateError('offline'));
    return ScheduleQueryResult(
      Schedule.fromList([
        ScheduleEntry(
          start: DateTime(2026, 12, 1, 9),
          end: DateTime(2026, 12, 1, 10),
          title: 'Math',
          details: '',
          professor: '',
          room: '',
          type: ScheduleEntryType.Class,
        ),
      ])..urls.addAll([if (url case final page?) page]),
      [
        if (incomplete)
          ParseError.missingRange('extra feed down', StackTrace.current),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected call: $invocation');
}
