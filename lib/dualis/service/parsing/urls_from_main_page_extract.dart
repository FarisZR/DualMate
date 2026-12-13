import 'package:dualmate/dualis/service/dualis_website_model.dart';
import 'package:dualmate/common/util/parsing_utils.dart';
import 'package:dualmate/dualis/service/parsing/dualis_html_utils.dart';
import 'package:html/parser.dart';

class UrlsFromMainPageExtract {
  void parseMainPage(
    String body,
    DualisUrls dualsUrls,
    String endpointUrl,
  ) {
    parseOrThrow(() => _parseMainPage(body, dualsUrls, endpointUrl));
  }

  void _parseMainPage(
    String body,
    DualisUrls dualisUrls,
    String endpointUrl,
  ) {
    var document = parse(body);

    var courseResultsElement = getElementByClassName(document, "link000307");
    var studentResultsElement = getElementByClassName(document, "link000310");
    var monthlyScheduleElement = getElementByClassName(document, "link000031");
    var logoutElement = getElementById(document, "logoutButton");

    dualisUrls.courseResultUrl =
      endpointUrl + (courseResultsElement.attributes['href'] ?? "");

    dualisUrls.studentResultsUrl =
      endpointUrl + (studentResultsElement.attributes['href'] ?? "");

    dualisUrls.monthlyScheduleUrl =
      endpointUrl + (monthlyScheduleElement.attributes["href"] ?? "");

    dualisUrls.logoutUrl =
        endpointUrl + (logoutElement.attributes['href'] ?? "");
  }
}
