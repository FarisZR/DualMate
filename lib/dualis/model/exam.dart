import 'package:dualmate/dualis/model/exam_grade.dart';

enum ExamState {
  Passed,
  Failed,
  Pending,
}

class Exam {
  final String name;
  final ExamGrade grade;
  final String semester;

  Exam(this.name, this.grade, this.semester);
}
