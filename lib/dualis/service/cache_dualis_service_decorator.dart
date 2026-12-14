import 'package:dualmate/common/util/cancellation_token.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/semester.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/service/dualis_service.dart';

///
/// Decorator class to cache the responses of a dualis service
///
class CacheDualisServiceDecorator extends DualisService {
  final DualisService _service;

  List<Module>? _allModulesCached;
  List<String>? _allSemesterNamesCached;
  final Map<String, Semester> _semestersCached = {};
  StudyGrades? _studyGradesCached;

  CacheDualisServiceDecorator(this._service);

  @override
  Future<LoginResult> login(
    String username,
    String password, [
    CancellationToken? cancellationToken,
  ]) {
    return _service.login(username, password, cancellationToken);
  }

  @override
  Future<List<Module>> queryAllModules([
    CancellationToken? cancellationToken,
  ]) async {
    return _allModulesCached ??= await _service.queryAllModules(
      cancellationToken,
    );
  }

  @override
  Future<Semester> querySemester(
    String name, [
    CancellationToken? cancellationToken,
  ]) async {
    return _semestersCached[name] ??= await _service.querySemester(
      name,
      cancellationToken,
    );
  }

  @override
  Future<List<String>> querySemesterNames([
    CancellationToken? cancellationToken,
  ]) async {
    return _allSemesterNamesCached ??= await _service.querySemesterNames(
      cancellationToken,
    );
  }

  @override
  Future<StudyGrades> queryStudyGrades([
    CancellationToken? cancellationToken,
  ]) async {
    return _studyGradesCached ??= await _service.queryStudyGrades(
      cancellationToken,
    );
  }

  @override
  void clearCache() {
    _allModulesCached = null;
    _allSemesterNamesCached = null;
    _semestersCached.clear();
    _studyGradesCached = null;
    _service.clearCache();
  }

  @override
  Future<void> logout([
    CancellationToken? cancellationToken,
  ]) async {
    await _service.logout(cancellationToken);
    clearCache();
  }
}
