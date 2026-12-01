import 'dart:async';
import 'dart:io';

import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_entry.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/combined_schedule_source.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';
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
  test('identical lessons retain independent source identity', () async {
    final combined = CombinedScheduleSource({'b4': _Source(), 'b6': _Source()});
    final result = await combined.querySchedule(DateTime(2026), DateTime(2027));
    expect(result.schedule.entries.map((e) => e.sourceIdentity), ['b4', 'b6']);
    expect(
      result.schedule.entries[0].equalsWithIdIgnored(
        result.schedule.entries[1],
      ),
      isFalse,
    );
    expect(
      result.schedule.entries[0].copyWith(title: 'Changed').sourceIdentity,
      'b4',
    );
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

  test(
    'one failed source yields an incomplete result with the healthy entries',
    () async {
      final combined = CombinedScheduleSource({
        'b4': _Source(),
        'b6': _Source(fail: true),
      });
      final result = await combined.querySchedule(
        DateTime(2026),
        DateTime(2027),
      );
      expect(result.schedule.entries.map((e) => e.sourceIdentity), ['b4']);
      // Incomplete results are never persisted, so the failed source's
      // offline cache cannot be overwritten.
      expect(result.isComplete, isFalse);
      expect(result.failedSourceIdentities, {'b6'});
    },
  );

  test(
    'a dropped socket on an additional source keeps the main source',
    () async {
      final combined = CombinedScheduleSource({
        'main': _Source(),
        'extra': _Source(throwSocket: true),
      });
      final result = await combined.querySchedule(
        DateTime(2026),
        DateTime(2027),
      );
      expect(result.schedule.entries.single.sourceIdentity, 'main');
      expect(result.failedSourceIdentities, {'extra'});
    },
  );

  test('parse errors are attributed to their source', () async {
    final combined = CombinedScheduleSource({
      'main': _Source(),
      'extra': _Source(incomplete: true),
    });
    final result = await combined.querySchedule(DateTime(2026), DateTime(2027));
    expect(result.failedSourceIdentities, {'extra'});
  });

  test('a stalled extra source times out without hiding the main one', () {
    fakeAsync((async) {
      final stalled = _WaitingSource();
      final combined = CombinedScheduleSource({
        'main': _Source(),
        'extra': stalled,
      }, perSourceTimeout: const Duration(seconds: 45));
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
  _Source({
    this.fail = false,
    this.duplicate = false,
    this.throwSocket = false,
    this.incomplete = false,
  });
  @override
  bool canQuery() => true;
  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? token,
  ]) async {
    if (fail) throw ScheduleQueryFailedException('offline');
    if (throwSocket) {
      throw const SocketException('Connection closed before headers');
    }
    if (incomplete) {
      return ScheduleQueryResult(Schedule(), [
        ParseError.missingRange('HTTP 503', StackTrace.current),
      ]);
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
