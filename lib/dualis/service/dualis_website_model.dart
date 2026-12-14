import 'package:dualmate/dualis/model/exam.dart';

const String dualisEndpoint = "https://dualis.dhbw.de";

///
/// Stores all important urls to navigate within dualis. It also handles the
/// access token contained within the urls.
///
class DualisUrls {
  late String courseResultUrl;
  late String studentResultsUrl;
  late String logoutUrl;
  late String mainPageUrl;
  late String monthlyScheduleUrl;

  Map<String, String> semesterCourseResultUrls = {};
}

class DualisSemester {
  final String semesterName;
  final String semesterCourseResultsUrl;

  DualisSemester(this.semesterName, this.semesterCourseResultsUrl);
}

class DualisModule {
  final String id;
  final String name;
  final String finalGrade;
  final String credits;
  final String detailsUrl;
  final ExamState state;

  DualisModule(
    this.id,
    this.name,
    this.finalGrade,
    this.credits,
    this.state,
    this.detailsUrl,
  );
}
