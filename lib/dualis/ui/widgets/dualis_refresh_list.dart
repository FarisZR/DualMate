import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/widgets/content_width.dart';
import 'package:dualmate/common/ui/widgets/expressive_refresh.dart';
import 'package:dualmate/common/ui/widgets/refresh_failed_banner.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:flutter/material.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

/// Scrolling page of the Dualis section with refresh and failure notice.
class DualisRefreshList extends StatelessWidget {
  final bool Function(StudyGradesViewModel model) hasContent;
  final List<Widget> slivers;

  const DualisRefreshList({
    super.key,
    required this.hasContent,
    required this.slivers,
  });

  @override
  Widget build(BuildContext context) {
    return PropertyChangeConsumer<StudyGradesViewModel, String>(
      properties: const [
        'refreshFailed',
        'isLoadingStudyGrades',
        'isLoadingCurrentSemester',
      ],
      builder: (context, model, _) {
        if (model == null) return const SizedBox.shrink();
        final l = L.of(context);
        final hasContent = this.hasContent(model);
        final isLoading =
            model.isLoadingStudyGrades || model.isLoadingCurrentSemester;
        return ContentWidth(
          child: Column(
            children: [
              RefreshFailedBanner(
                message: !model.refreshFailed
                    ? null
                    : hasContent
                    ? l.refreshFailedShowingSaved
                    : l.loadFailedCheckConnection,
                isRetrying: isLoading,
                onRetry: () => model.refreshData(force: true),
              ),
              Expanded(
                child: ExpressiveRefresh(
                  // Empty sections show their own indicator in place.
                  isLoading: isLoading && hasContent,
                  onRefresh: () => model.refreshData(force: true),
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: slivers,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
