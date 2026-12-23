import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/dualis/ui/widgets/dualis_refresh_list.dart';
import 'package:dualmate/dualis/ui/widgets/dualis_sliver_content_transition.dart';
import 'package:dualmate/dualis/ui/widgets/result_tile.dart';
import 'package:dualmate/common/ui/motion.dart';
import 'package:dualmate/common/ui/text_styles.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

class StudyOverviewPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DualisRefreshList(
      hasContent: (model) => model.hasStudyGrades,
      slivers: <Widget>[
        SliverToBoxAdapter(child: _buildGpaCredits()),
        SliverToBoxAdapter(
          child: PropertyChangeConsumer<StudyGradesViewModel, String>(
            properties: const ['allModules', 'refreshFailed'],
            builder: (context, model, _) =>
                model == null ||
                    (model.refreshFailed && model.allModules.isEmpty)
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                    child: Text(
                      L.of(context).dualisOverviewModuleGrades,
                      style: sectionTitleStyle(context),
                    ),
                  ),
          ),
        ),
        PropertyChangeConsumer<StudyGradesViewModel, String>(
          properties: const [
            'allModules',
            'isLoadingAllModules',
            'isLoadingStudyGrades',
          ],
          builder:
              (
                BuildContext context,
                StudyGradesViewModel? model,
                Set<String>? properties,
              ) {
                if (model == null) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }

                if (model.isLoadingStudyGrades &&
                    !model.hasStudyGrades &&
                    model.allModules.isEmpty) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                final showLoading =
                    model.isLoadingAllModules && model.allModules.isEmpty;
                return DualisSliverContentTransition(
                  showLoading: showLoading,
                  contentKey: 'modules',
                  loadingKey: const ValueKey<String>('dualis_modules_loading'),
                  contentBuilder: (_) => _OverviewModulesSliver(
                    key: ValueKey<String>(
                      'dualis_modules_ready_${model.allModules.length}',
                    ),
                    modules: model.allModules,
                  ),
                );
              },
        ),
      ],
    );
  }

  Widget _buildGpaCredits() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: PropertyChangeConsumer<StudyGradesViewModel, String>(
        properties: const ['studyGrades', 'isLoadingStudyGrades'],
        builder:
            (
              BuildContext context,
              StudyGradesViewModel? model,
              Set<String>? properties,
            ) {
              if (model == null) return const SizedBox.shrink();

              return AnimatedSwitcher(
                duration: contentTransitionDuration(context),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                // The default builder keys by child. A refresh that fails at
                // once would then put the same key in the stack twice.
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: model.isLoadingStudyGrades && !model.hasStudyGrades
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(
                          child: ExpressiveLoadingIndicator(
                            key: ValueKey<String>(
                              'dualis_overview_summary_loading',
                            ),
                          ),
                        ),
                      )
                    : !model.hasStudyGrades
                    ? const SizedBox.shrink()
                    : _OverviewSummary(
                        key: const ValueKey<String>('dualis_overview_summary'),
                        grades: model.studyGrades,
                      ),
              );
            },
      ),
    );
  }
}

class _OverviewSummary extends StatelessWidget {
  final StudyGrades grades;
  const _OverviewSummary({super.key, required this.grades});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l = L.of(context);
    final gained = grades.creditsGained;
    final total = grades.creditsTotal;
    final number = NumberFormat.decimalPattern(l.locale.toString()).format;
    final totalGpaText = number(grades.gpaTotal);
    final mainGpaText = number(grades.gpaMainModules);
    final showMainGpa =
        grades.gpaMainModules > 0 && mainGpaText != totalGpaText;
    final totalGpa = _GpaMetric(
      label: l.dualisOverviewGpaTotalModules,
      value: totalGpaText,
      background: colors.primaryContainer,
      foreground: colors.onPrimaryContainer,
    );
    final mainGpa = showMainGpa
        ? _GpaMetric(
            label: l.dualisOverviewGpaMainModules,
            value: mainGpaText,
            background: colors.secondaryContainer,
            foreground: colors.onSecondaryContainer,
          )
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (mainGpa == null)
          totalGpa
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth <
                  MediaQuery.textScalerOf(context).scale(300)) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [totalGpa, const SizedBox(height: 8), mainGpa],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: totalGpa),
                    const SizedBox(width: 8),
                    Expanded(child: mainGpa),
                  ],
                ),
              );
            },
          ),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  children: [
                    Text(
                      l.dualisOverviewCredits,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      '${number(gained)} / ${number(total)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                if (total > 0) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    semanticsLabel: l.dualisOverviewCredits,
                    value: (gained / total).clamp(0, 1),
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GpaMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color background;
  final Color foreground;
  const _GpaMetric({
    required this.label,
    required this.value,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: text.labelLarge?.copyWith(color: foreground)),
            const SizedBox(height: 8),
            Text(
              value,
              style: text.displaySmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewModulesSliver extends StatelessWidget {
  final List<Module> modules;
  const _OverviewModulesSliver({super.key, required this.modules});

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: modules.length,
      addAutomaticKeepAlives: false,
      itemBuilder: (context, index) {
        final module = modules[index];
        return ResultTile(
          key: ValueKey('dualis_overview_module_row_$index'),
          title: module.name,
          subtitle:
              '${L.of(context).dualisOverviewCredits} · ${module.credits}',
          grade: module.grade,
          state: module.state,
          first: index == 0,
          last: index == modules.length - 1,
        );
      },
    );
  }
}
