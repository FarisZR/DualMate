import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/model/login_result.dart';
import 'package:dualmate/dualis/service/dualis_scraper.dart';
import 'package:dualmate/dualis/model/exam.dart';
import 'package:dualmate/dualis/service/dualis_website_model.dart';
import 'package:dualmate/dualis/service/fake_data_dualis_scraper.dart';
import 'package:dualmate/schedule/model/schedule.dart';

///
/// This DualisScraper decorator allows to enter specific fake account
/// information in order to get beyond the Dualis login without having a
/// dualis account.
/// Background: The Google Play review process needs login credentials to every
/// restricted area of the app.
///
class FakeAccountDualisScraperDecorator
    implements DualisScraper, DualisScraperOperationSnapshot {
  static const String demoUsername = "review@dualmate.app";
  static const String demoPassword = "DualisDemo2026!";

  final DualisScraper _fakeDualisScraper;
  final DualisScraper _originalDualisScraper;

  late DualisScraper _currentDualisScraper;

  FakeAccountDualisScraperDecorator(
    this._originalDualisScraper, {
    DualisScraper? fakeDualisScraper,
  }) : _fakeDualisScraper = fakeDualisScraper ?? FakeDataDualisScraper() {
    _currentDualisScraper = _originalDualisScraper;
  }

  @override
  DualisScraper scraperForOperation() => _currentDualisScraper;

  @override
  bool isLoggedIn() {
    return _currentDualisScraper.isLoggedIn();
  }

  @override
  Future<List<DualisModule>> loadAllModules([
    CancellationToken? cancellationToken,
  ]) {
    return _currentDualisScraper.loadAllModules(cancellationToken);
  }

  @override
  Future<List<Exam>> loadModuleExams(
    String moduleDetailsUrl, [
    CancellationToken? cancellationToken,
  ]) {
    return _currentDualisScraper.loadModuleExams(
      moduleDetailsUrl,
      cancellationToken,
    );
  }

  @override
  Future<Schedule> loadMonthlySchedule(
    DateTime dateInMonth,
    CancellationToken? cancellationToken,
  ) {
    return _currentDualisScraper.loadMonthlySchedule(
      dateInMonth,
      cancellationToken,
    );
  }

  @override
  Future<List<DualisModule>> loadSemesterModules(
    String semesterName, [
    CancellationToken? cancellationToken,
  ]) {
    return _currentDualisScraper.loadSemesterModules(
      semesterName,
      cancellationToken,
    );
  }

  @override
  Future<List<DualisSemester>> loadSemesters([
    CancellationToken? cancellationToken,
  ]) {
    return _currentDualisScraper.loadSemesters(cancellationToken);
  }

  @override
  Future<StudyGrades> loadStudyGrades(CancellationToken? cancellationToken) {
    return _currentDualisScraper.loadStudyGrades(cancellationToken);
  }

  @override
  Future<LoginResult> login(
    String username,
    String password,
    CancellationToken? cancellationToken,
  ) {
    return _select(
      username,
      password,
    ).login(username, password, cancellationToken);
  }

  @override
  Future<LoginResult> loginWithPreviousCredentials(
    CancellationToken? cancellationToken,
  ) {
    return _currentDualisScraper.loginWithPreviousCredentials(
      cancellationToken,
    );
  }

  @override
  Future<void> logout(CancellationToken? cancellationToken) async {
    try {
      await _currentDualisScraper.logout(cancellationToken);
    } finally {
      _currentDualisScraper = _originalDualisScraper;
    }
  }

  @override
  void setLoginCredentials(String username, String password) {
    _select(username, password).setLoginCredentials(username, password);
  }

  DualisScraper _select(String username, String password) {
    final isDemoAccount =
        username.trim() == demoUsername && password.trim() == demoPassword;
    return _currentDualisScraper = isDemoAccount
        ? _fakeDualisScraper
        : _originalDualisScraper;
  }
}
