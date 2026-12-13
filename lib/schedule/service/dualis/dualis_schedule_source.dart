import 'package:dualmate/common/util/service_request_failed.dart';
import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/common/util/date_utils.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:dualmate/dualis/service/dualis_scraper.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';
import 'package:dualmate/common/util/parsing_utils.dart';
import 'package:dualmate/schedule/model/schedule.dart';
import 'package:dualmate/schedule/model/schedule_query_result.dart';
import 'package:dualmate/schedule/service/schedule_source.dart';

class DualisScheduleSource extends ScheduleSource {
  final DualisScraper _dualisScraper;
  bool _hasCredentials = false;

  DualisScheduleSource(this._dualisScraper);

  @override
  Future<ScheduleQueryResult> querySchedule(
    DateTime from,
    DateTime to, [
    CancellationToken? cancellationToken,
  ]) async {
    var token = cancellationToken ?? CancellationToken();
    final scraper = captureDualisScraperForOperation(_dualisScraper);
    DateTime current = toStartOfMonth(from);

    var schedule = Schedule();
    var allErrors = <ParseError>[];

    if (!scraper.isLoggedIn()) {
      final result = await scraper.loginWithPreviousCredentials(token);
      token.throwIfCancelled();
      if (result != LoginResult.LoggedIn) {
        throw ScheduleQueryFailedException(
          ServiceRequestFailed('Dualis login failed'),
        );
      }
    }

    while (to.isAfter(current) && !token.isCancelled()) {
      try {
        var monthSchedule = await scraper.loadMonthlySchedule(current, token);

        schedule.merge(monthSchedule);
      } on OperationCancelledException {
        rethrow;
      } on ParseException catch (ex, trace) {
        allErrors.add(ParseError.missingRange(ex, trace));
      } catch (e, trace) {
        print(trace);
        throw ScheduleQueryFailedException(e, trace);
      }

      current = toNextMonth(current);
    }

    if (token.isCancelled()) throw OperationCancelledException();

    schedule = schedule.trim(from, to);

    return ScheduleQueryResult(schedule, allErrors);
  }

  Future<void> setLoginCredentials(Credentials credentials) async {
    _hasCredentials = credentials.allFieldsFilled();
    _dualisScraper.setLoginCredentials(
      credentials.username,
      credentials.password,
    );
  }

  @override
  bool canQuery() {
    return _hasCredentials || _dualisScraper.isLoggedIn();
  }
}
