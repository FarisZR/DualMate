import 'package:dualmate/common/data/database_access.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/date_management/business/date_entry_provider.dart';
import 'package:dualmate/date_management/data/date_entry_repository.dart';
import 'package:dualmate/date_management/model/date_entry.dart';
import 'package:dualmate/date_management/model/date_search_parameters.dart';
import 'package:dualmate/date_management/service/date_management_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<DateEntryRepository> _openRepository() async {
  sqfliteFfiInit();
  final db = await DatabaseAccess.open(
    inMemoryDatabasePath,
    factory: databaseFactoryFfi,
  );
  addTearDown(db.close);
  return DateEntryRepository(DatabaseAccess(database: db));
}

void main() {
  for (final (past, future) in [(true, false), (false, true), (true, true)]) {
    test('cached and fresh dates agree, past=$past future=$future', () async {
      final provider = DateEntryProvider(
        _CompleteFeed(),
        await _openRepository(),
      );
      final parameters = DateSearchParameters(past, future, '2026', 'test');

      final fresh = await provider.getDateEntries(
        parameters,
        CancellationToken(),
      );
      final cached = await provider.getCachedDateEntries(parameters);

      String describe(DateEntry entry) =>
          '${entry.description} ${entry.start} ${entry.end} ${entry.room}';
      expect(cached.map(describe), fresh.map(describe));
    });
  }

  test('a future-only refresh keeps past dates available offline', () async {
    final repository = await _openRepository();
    final service = _CompleteFeed();
    final provider = DateEntryProvider(service, repository);

    final future = await provider.getDateEntries(
      DateSearchParameters(false, true, '2026', 'test'),
      CancellationToken(),
    );
    expect(future.map((entry) => entry.description), ['later']);

    final offline = DateEntryProvider(service, repository);
    final past = await offline.getCachedDateEntries(
      DateSearchParameters(true, false, '2026', 'test'),
    );
    expect(past.map((entry) => entry.description), ['earlier']);
    expect(service.requests, [('test', '2026')]);
  });
}

class _CompleteFeed extends DateManagementService {
  final requests = <(String, String)>[];

  @override
  Future<List<DateEntry>> queryAllDates(
    String databaseName,
    String year,
    CancellationToken cancellationToken,
  ) async {
    requests.add((databaseName, year));
    final now = DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().millisecondsSinceEpoch,
    );
    DateEntry entry(String description, int days) {
      final date = now.add(Duration(days: days));
      return DateEntry(
        description: description,
        year: year,
        databaseName: databaseName,
        comment: '',
        start: date,
        end: date,
        room: '',
      );
    }

    final ongoing = DateEntry(
      description: 'ongoing',
      year: year,
      databaseName: databaseName,
      comment: '',
      start: now.subtract(const Duration(days: 1)),
      end: now.add(const Duration(days: 1)),
      room: 'Aula',
    );
    return [entry('earlier', -7), ongoing, entry('later', 7)];
  }
}
