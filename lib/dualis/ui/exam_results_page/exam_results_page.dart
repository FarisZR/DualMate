import 'package:collection/collection.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/dualis/model/exam.dart';
import 'package:dualmate/dualis/model/exam_grade.dart';
import 'package:dualmate/dualis/model/semester.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/dualis/ui/widgets/dualis_refresh_list.dart';
import 'package:dualmate/dualis/ui/widgets/dualis_sliver_content_transition.dart';
import 'package:dualmate/dualis/ui/widgets/result_tile.dart';
import 'package:flutter/material.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class ExamResultsPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DualisRefreshList(
      hasContent: (model) => model.currentSemester.modules.isNotEmpty,
      slivers: <Widget>[
        SliverToBoxAdapter(child: _SemesterSelector()),
        PropertyChangeConsumer<StudyGradesViewModel, String>(
          properties: const ['currentSemester', 'isLoadingCurrentSemester'],
          builder:
              (
                BuildContext context,
                StudyGradesViewModel? model,
                Set<String>? properties,
              ) {
                if (model == null) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }

                final showLoading =
                    model.isLoadingCurrentSemester &&
                    model.currentSemester.modules.isEmpty;
                return DualisSliverContentTransition(
                  showLoading: showLoading,
                  contentKey: model.currentSemesterName,
                  loadingKey: const ValueKey<String>('dualis_semester_loading'),
                  contentBuilder: (context) =>
                      _ExamResultsSliver(semester: model.currentSemester),
                );
              },
        ),
      ],
    );
  }
}

class _SemesterSelector extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: PropertyChangeConsumer<StudyGradesViewModel, String>(
        properties: const ['currentSemesterName', 'semesterNames'],
        builder: (context, model, _) {
          if (model == null) return const SizedBox.shrink();
          return MenuAnchor(
            menuChildren: [
              for (final name in model.allSemesterNames)
                MenuItemButton(
                  leadingIcon: name == model.currentSemesterName
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onPressed: () => model.selectSemester(name),
                  child: Text(name),
                ),
            ],
            builder: (context, controller, _) => FilledButton(
              // A menu, so it must not look like the selected view above it.
              style: FilledButton.styleFrom(
                backgroundColor: colors.surfaceContainer,
                foregroundColor: colors.onSurface,
                iconColor: colors.onSurfaceVariant,
                minimumSize: const Size.fromHeight(56),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: model.allSemesterNames.isEmpty
                  ? null
                  : () => controller.isOpen
                        ? controller.close()
                        : controller.open(),
              child: Row(
                children: [
                  const Icon(Icons.calendar_month_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      model.currentSemesterName.isEmpty
                          ? L.of(context).dualisExamResultsSemesterSelect
                          : model.currentSemesterName,
                    ),
                  ),
                  const Icon(Icons.expand_more_rounded),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ExamResultsSliver extends StatelessWidget {
  const _ExamResultsSliver({required this.semester});
  final Semester semester;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final theme = Theme.of(context);
    // Flatten only the indices. Exam widgets and labels stay lazy.
    final starts = <int>[];
    var count = 0;
    for (final module in semester.modules) {
      starts.add(count);
      count += 1 + module.exams.length;
    }
    return SliverList.builder(
      itemCount: count,
      addAutomaticKeepAlives: false,
      itemBuilder: (context, index) {
        final moduleIndex = lowerBound(starts, index + 1) - 1;
        final module = semester.modules[moduleIndex];
        final examIndex = index - starts[moduleIndex] - 1;
        if (examIndex < 0) {
          return Padding(
            key: ValueKey('dualis_exam_module_header_$moduleIndex'),
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 10),
            child: Semantics(
              header: true,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(
                    module.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  Text(
                    '${l.dualisExamResultsCreditsColumnHeader} · ${module.credits}',
                    style: theme.textTheme.labelLarge,
                  ),
                ],
              ),
            ),
          );
        }
        final exam = module.exams[examIndex];
        final grade = exam.grade;
        return ResultTile(
          key: ValueKey('dualis_exam_row_${moduleIndex}_$examIndex'),
          title: exam.name,
          subtitle: exam.semester,
          grade: switch (grade.state) {
            ExamGradeState.NotGraded => l.examPending,
            ExamGradeState.Graded => grade.gradeValue,
            ExamGradeState.Passed => l.examPassed,
            ExamGradeState.Failed => l.examNotPassed,
          },
          state: switch (grade.state) {
            ExamGradeState.NotGraded => ExamState.Pending,
            ExamGradeState.Graded => null,
            ExamGradeState.Passed => ExamState.Passed,
            ExamGradeState.Failed => ExamState.Failed,
          },
          first: examIndex == 0,
          last: examIndex == module.exams.length - 1,
        );
      },
    );
  }
}
