import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/expressive_loading_indicator.dart';
import 'package:dualmate/common/ui/widgets/content_width.dart';
import 'package:dualmate/dualis/ui/exam_results_page/exam_results_page.dart';
import 'package:dualmate/dualis/ui/login/dualis_login_page.dart';
import 'package:dualmate/dualis/ui/study_overview/study_overview_page.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/ui/navigation/section_visibility.dart';
import 'package:dualmate/ui/pager_widget.dart';
import 'package:dualmate/common/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:property_change_notifier/property_change_notifier.dart';
import 'package:provider/provider.dart';

class DualisPage extends StatefulWidget {
  const DualisPage({super.key});

  @override
  State<DualisPage> createState() => _DualisPageState();
}

class _DualisPageState extends State<DualisPage> with WidgetsBindingObserver {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = SectionVisibility.of(context);
    if (visible == _visible) return;
    _visible = visible;
    // Dependencies change during build; notify the view model afterwards.
    if (visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _activateIfVisible());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }

    _activateIfVisible();
  }

  void _activateIfVisible() {
    if (!mounted || !_visible) return;

    final viewModel = Provider.of<StudyGradesViewModel>(context, listen: false);
    viewModel.onPageVisible();
  }

  @override
  Widget build(BuildContext context) {
    StudyGradesViewModel viewModel = Provider.of<StudyGradesViewModel>(
      context,
      listen: false,
    );

    return PropertyChangeProvider<StudyGradesViewModel, String>(
      value: viewModel,
      child: PropertyChangeConsumer<StudyGradesViewModel, String>(
        properties: const ["loginState"],
        builder:
            (
              BuildContext context,
              StudyGradesViewModel? model,
              Set<String>? properties,
            ) {
              final current = model ?? viewModel;
              final child = switch (current.loginState) {
                LoginState.LoggedIn => PagerWidget(
                  key: const ValueKey<String>('dualis_logged_in_pager'),
                  pagesId: "dualis_pager",
                  pages: <PageDefinition>[
                    PageDefinition(
                      text: L.of(context).pageDualisOverview,
                      icon: Icons.insights_outlined,
                      selectedIcon: Icons.insights_rounded,
                      builder: (BuildContext context) => StudyOverviewPage(),
                    ),
                    PageDefinition(
                      text: L.of(context).pageDualisExams,
                      icon: Icons.fact_check_outlined,
                      selectedIcon: Icons.fact_check_rounded,
                      builder: (BuildContext context) => ExamResultsPage(),
                    ),
                  ],
                ),
                LoginState.Initializing ||
                LoginState.RestoringSession => const Center(
                  key: ValueKey<String>('dualis_restoring_page'),
                  child: ExpressiveLoadingIndicator(),
                ),
                _ => const DualisLoginPage(
                  key: ValueKey<String>('dualis_login_page'),
                ),
              };

              return ContentWidth(
                child: AnimatedSwitcher(
                  duration: contentTransitionDuration(context),
                  child: child,
                ),
              );
            },
      ),
    );
  }
}
