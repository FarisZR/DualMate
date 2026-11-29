import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/date_management/data/date_entry_repository.dart';
import 'package:dualmate/date_management/model/date_entry.dart';
import 'package:dualmate/date_management/model/date_search_parameters.dart';
import 'package:dualmate/date_management/service/date_management_service.dart';

class DateEntryProvider {
  final DateManagementService _dateEntryService;
  final DateEntryRepository _dateEntryRepository;

  DateEntryProvider(this._dateEntryService, this._dateEntryRepository);

  Future<List<DateEntry>> getCachedDateEntries(
    DateSearchParameters parameters,
  ) async {
    final cachedEntries = await _dateEntryRepository.queryAllDateEntries(
      parameters.databaseName,
      parameters.year,
    );
    return _select(cachedEntries, parameters);
  }

  Future<List<DateEntry>> getDateEntries(
    DateSearchParameters parameters,
    CancellationToken cancellationToken,
  ) async {
    var updatedEntries = await _dateEntryService.queryAllDates(
      parameters.databaseName,
      parameters.year,
      cancellationToken,
    );

    cancellationToken.throwIfCancelled();
    await _dateEntryRepository.replaceDateEntries(
      parameters.databaseName,
      parameters.year,
      updatedEntries,
    );

    return _select(updatedEntries, parameters);
  }

  List<DateEntry> _select(
    List<DateEntry> entries,
    DateSearchParameters parameters,
  ) {
    final now = DateTime.now();
    return entries
        .where(
          (entry) =>
              entry.databaseName == parameters.databaseName &&
              (parameters.includePast || !entry.start.isBefore(now)) &&
              (parameters.includeFuture || !entry.end.isAfter(now)),
        )
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }
}
