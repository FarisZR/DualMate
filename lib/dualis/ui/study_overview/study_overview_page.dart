import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/dualis/model/module.dart';
import 'package:dualmate/dualis/model/study_grades.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/dualis/ui/widgets/dualis_sliver_content_transition.dart';
import 'package:dualmate/dualis/ui/widgets/result_tile.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:property_change_notifier/property_change_notifier.dart';
import 'package:provider/provider.dart';

class StudyOverviewPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final viewModel = Provider.of<StudyGradesViewModel>(context, listen: false);

    return RefreshIndicator(
      onRefresh: () => viewModel.refreshData(force: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverToBoxAdapter(child: buildGpaCredits(context)),
          SliverToBoxAdapter(child: buildModulesTitle(context)),
          PropertyChangeConsumer<StudyGradesViewModel, String>(
            properties: const ['allModules', 'isLoadingAllModules'],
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
                      model.isLoadingAllModules && model.allModules.isEmpty;
                  return DualisSliverContentTransition(
                    showLoading: showLoading,
                    contentKey: model.allModules,
                    loadingBuilder: (_) => const SliverToBoxAdapter(
                      child: _OverviewModulesLoadingPlaceholder(
                        key: ValueKey<String>('dualis_modules_loading'),
                      ),
                    ),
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
      ),
    );
  }

  Widget buildGpaCredits(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          PropertyChangeConsumer<StudyGradesViewModel, String>(
            properties: const ['studyGrades', 'isLoadingStudyGrades'],
            builder:
                (
                  BuildContext context,
                  StudyGradesViewModel? model,
                  Set<String>? properties,
                ) {
                  if (model == null) return const SizedBox.shrink();

                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: model.isLoadingStudyGrades
                        ? const _OverviewSummaryLoadingPlaceholder(
                            key: ValueKey<String>(
                              'dualis_overview_summary_loading',
                            ),
                          )
                        : _OverviewSummary(
                            key: const ValueKey<String>(
                              'dualis_overview_summary',
                            ),
                            grades: model.studyGrades,
                          ),
                  );
                },
          ),
        ],
      ),
    );
  }

  Widget buildModulesTitle(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          L.of(context).dualisOverviewModuleGrades,
          style: Theme.of(context).textTheme.titleLarge,
        ),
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
    final showMainGpa = grades.gpaMainModules > 0 && mainGpaText != totalGpaText;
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
            background: colors.tertiaryContainer,
            foreground: colors.onTertiaryContainer,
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

class _OverviewSummaryLoadingPlaceholder extends StatelessWidget {
  const _OverviewSummaryLoadingPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: const [
          _MetricLoadingRow(),
          SizedBox(height: 8),
          _MetricLoadingRow(),
          SizedBox(height: 8),
          _MetricLoadingRow(),
        ],
      ),
    );
  }
}

class _MetricLoadingRow extends StatelessWidget {
  const _MetricLoadingRow();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest
        .withValues(alpha: 0.78);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Container(
          width: 86,
          height: 36,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Container(
            height: 16,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ],
    );
  }
}

class _OverviewModulesLoadingPlaceholder extends StatelessWidget {
  const _OverviewModulesLoadingPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest
        .withValues(alpha: 0.78);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        children: List<Widget>.generate(5, (index) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
        }),
      ),
    );
  }
}
