import 'dart:async';
import 'dart:io';

import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/combined_schedule_source.dart';
import 'package:dualmate/schedule/service/invalid_schedule_source.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
import 'package:dualmate/common/logging/diagnostic_exception_filter.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cancelling a combined refresh cancels every source', () async {
    final first = _WaitingSource();
    final second = _WaitingSource();
    final token = CancellationToken();
    final pending = CombinedScheduleSource({'b4': first, 'b6': second})
        .querySchedule(DateTime(2026), DateTime(2027), token);
    final expectation = expectLater(
      pending,
      throwsA(isA<OperationCancelledException>()),
    );
    token.cancel();
    await expectation;
    expect(first.cancelled, isTrue);
    expect(second.cancelled, isTrue);
  });
  test(
    'duplicate events are collapsed inside each source while URLs survive',
    () async {
      final combined = CombinedScheduleSource({
        'b4': _Source(duplicate: true),
        'b6': _Source(duplicate: true),
      });
      final result = await combined.querySchedule(
        DateTime(2026),
        DateTime(2027),
      );
      expect(result.schedule.entries, hasLength(2));
      expect(result.schedule.entries.map((e) => e.sourceIdentity), [
        'b4',
        'b6',
      ]);
      expect(result.schedule.urls, [
        'https://example.com/calendar',
        'https://example.com/calendar',
      ]);
    },
  );

  for (final (name, failure) in [
    ('a typed query failure', _Source(fail: true)),
    ('a dropped socket', _Source(throwSocket: true)),
  ]) {
    test('$name leaves the healthy entries visible', () async {
      final combined = CombinedScheduleSource({
        'main': _Source(),
        'extra': failure,
      });
      final result = await combined.querySchedule(
        DateTime(2026),
        DateTime(2027),
      );
      expect(result.schedule.entries.single.sourceIdentity, 'main');
      expect(result.isComplete, isFalse);
      expect(result.failedSourceIdentities, {'extra'});
      expect(result.schedule.urls, isNotEmpty);
      expect(result.browserFallbackUrl, isNull);
    });
  }

  test(
    'parse errors and the browser fallback come from the affected source',
    () async {
      const extraUrl = 'https://example.com/extra';
      final combined = CombinedScheduleSource({
        'main': _Source(),
        'extra': _Source(incomplete: true, browserFallbackUrl: extraUrl),
      });
      final result = await combined.querySchedule(
        DateTime(2026),
        DateTime(2027),
      );
      expect(result.failedSourceIdentities, {'extra'});
      expect(result.browserFallbackUrl, extraUrl);
    },
  );

  test('a stalled extra source times out without hiding the main one', () {
    fakeAsync((async) {
      final stalled = _WaitingSource();
      final combined = CombinedScheduleSource({
        'main': _Source(),
        'extra': stalled,
      });
      ScheduleQueryResult? result;
      combined
          .querySchedule(DateTime(2026), DateTime(2027), CancellationToken())
          .then((value) => result = value);

      async.elapse(const Duration(seconds: 44));
      expect(result, isNull);
      async.elapse(const Duration(seconds: 2));

      expect(result!.schedule.entries.single.sourceIdentity, 'main');
      expect(result!.failedSourceIdentities, {'extra'});
      expect(stalled.cancelled, isTrue);
    });
  });

  test(
    'an invalid extra source does not impose a deadline on the main one',
    () {
      fakeAsync((async) {
        final combined = CombinedScheduleSource({
          'main': _Source(delay: const Duration(seconds: 60)),
          'extra': InvalidScheduleSource(),
        });
        ScheduleQueryResult? result;
        combined.querySchedule(DateTime(2026), DateTime(2027)).then((value) {
          result = value;
        });
        async.elapse(const Duration(seconds: 61));

        expect(result?.schedule.entries.single.sourceIdentity, 'main');
        expect(result?.failedSourceIdentities, {'extra'});
      });
    },
  );

  test('every source failing still fails the query', () async {
    final combined = CombinedScheduleSource({
      'b4': _Source(fail: true),
      'b6': _Source(throwSocket: true),
    });
    await expectLater(
      combined.querySchedule(DateTime(2026), DateTime(2027)),
      throwsA(isA<ScheduleQueryFailedException>()),
    );
  });

  test(
    'all sources timing out fails as an expected external schedule failure',
    () {
      fakeAsync((async) {
        final first = _WaitingSource();
        final second = _WaitingSource();
        final combined = CombinedScheduleSource({'b4': first, 'b6': second});
        Object? error;
        unawaited(
          combined
              .querySchedule(
                DateTime(2026),
                DateTime(2027),
                CancellationToken(),
              )
              .then<void>((_) {}, onError: (Object e) => error = e),
        );

        async.elapse(const Duration(seconds: 46));

        expect(error, isA<ScheduleQueryFailedException>());
        expect(shouldSuppressDiagnosticsException(error!), isTrue);
        expect(first.cancelled, isTrue);
        expect(second.cancelled, isTrue);
      });
    },
  );
}

class _WaitingSource implements ScheduleSource {
  bool cancelled = false;
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) {
    final result = Completer<ScheduleQueryResult>();
    token!.setCancellationCallback(() {
      cancelled = true;
      result.completeError(OperationCancelledException());
    });
    return result.future;
  }
}

class _Source implements ScheduleSource {
  final bool fail;
  final bool duplicate;
  final bool throwSocket;
  final bool incomplete;
  final String? browserFallbackUrl;
  final Duration delay;
  _Source({
    this.fail = false,
    this.duplicate = false,
    this.throwSocket = false,
    this.incomplete = false,
    this.browserFallbackUrl,
    this.delay = Duration.zero,
  });
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (fail) throw ScheduleQueryFailedException('offline');
    if (throwSocket) {
      throw const SocketException('Connection closed before headers');
    }
    if (incomplete) {
      return ScheduleQueryResult(Schedule(), [
        ParseError.missingRange('Unreadable week', StackTrace.current),
      ], browserFallbackUrl: browserFallbackUrl);
    }
    final schedule = Schedule()
      ..addEntry(
        ScheduleEntry(
          start: from,
          end: from.add(const Duration(hours: 1)),
          title: 'Math',
          details: '',
          professor: '',
          room: '',
          type: ScheduleEntryType.Class,
        ),
      );
    if (duplicate) schedule.addEntry(schedule.entries.first);
    schedule.urls.add('https://example.com/calendar');
    return ScheduleQueryResult(schedule, []);
  }
}
