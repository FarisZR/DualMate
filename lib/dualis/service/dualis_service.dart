import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/login_result.dart';
import 'package:dualmate/dualis/model/semester.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/service/dualis_scraper.dart';

export 'package:dualmate/dualis/model/login_result.dart';

abstract class DualisService {
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]);

  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]);

  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]);

  Future<List<Module>> queryAllModules([
    CancellationToken? cancellationToken,
  ]);

  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]);

  Future<void> logout([
    CancellationToken? cancellationToken,
  ]);

  void clearCache();
}

class DualisServiceImpl extends DualisService {
  final DualisScraper _dualisScraper;

  DualisServiceImpl(this._dualisScraper);

  @override
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]) {
    return _dualisScraper.login(username, password, cancellationToken);
  }

  @override
  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]) {
    return captureDualisScraperForOperation(_dualisScraper)
        .loadStudyGrades(cancellationToken);
  }

  @override
  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]) async {
    final semesters = await captureDualisScraperForOperation(_dualisScraper)
        .loadSemesters(cancellationToken);
    return [for (final semester in semesters) semester.semesterName];
  }

  @override
  Future<List<Module>> queryAllModules([
    CancellationToken? cancellationToken,
  ]) async {
    final modules = await captureDualisScraperForOperation(_dualisScraper)
        .loadAllModules(cancellationToken);
    return [
      for (final module in modules)
        Module(
          [],
          module.id,
          module.name,
          module.credits,
          module.finalGrade,
          module.state,
        ),
    ];
  }

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) async {
    final scraper = captureDualisScraperForOperation(_dualisScraper);
    final semesterModules = await scraper.loadSemesterModules(
      name,
      cancellationToken,
    );

    final modules = <Module>[];
    for (final module in semesterModules) {
      modules.add(Module(
        await scraper.loadModuleExams(module.detailsUrl, cancellationToken),
        module.id,
        module.name,
        module.credits,
        module.finalGrade,
        module.state,
      ));
    }

    return Semester(name, modules);
  }

  @override
  Future<void> logout([
    CancellationToken? cancellationToken,
  ]) {
    return _dualisScraper.logout(cancellationToken);
  }

  @override
  void clearCache() {}
}
