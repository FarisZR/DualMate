import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/date_management/model/date_entry.dart';
import 'package:dualmate/date_management/service/parsing/all_dates_extract.dart';
import 'package:dualmate/dualis/service/session.dart';

class DateManagementService {
  Future<List<DateEntry>> queryAllDates(
    String databaseName,
    String year,
    CancellationToken cancellationToken,
  ) async {
    var queryResult = await Session().get(
      _buildRequestUrl(databaseName, year),
      cancellationToken,
    );

    var allDates = AllDatesExtract().extractAllDates(queryResult, databaseName);

    return allDates;
  }

  String _buildRequestUrl(String databaseName, String year) {
    var url = "https://it.dhbw-stuttgart.de/DHermine/?page=texport";

    url += "&sel_typ=pub";
    url += "&sel_jahrgang= $year";
    url += "&sel_bezeichnung=*";
    url += "&selection=**";
    url += "&permission=show";
    url += "&sessionid=";
    url += "&user=nobody";
    url += "&DB=$databaseName";
    url += "&field=Datum&sort=ASC";

    return url;
  }
}
