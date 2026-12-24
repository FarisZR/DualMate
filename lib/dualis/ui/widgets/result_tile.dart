import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/dualis/model/exam.dart';
import 'package:flutter/material.dart';

/// One lazy list child. Result groups never need to build off-screen exams.
class ResultTile extends StatelessWidget {
  const ResultTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.grade,
    required this.state,
    required this.first,
    required this.last,
  });

  final String title;
  final String subtitle;
  final String grade;
  final ExamState? state;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l = L.of(context);
    final status = switch (state) {
      ExamState.Passed => (Icons.check_circle_outline_rounded, l.examPassed),
      ExamState.Failed => (Icons.cancel_outlined, l.examNotPassed),
      ExamState.Pending => (Icons.schedule_rounded, l.examPending),
      null => null,
    };
    final failed = state == ExamState.Failed;
    // Solid, because on a red phone theme both containers are the same pink.
    final foreground = failed ? colors.onError : colors.onSecondaryContainer;
    const outer = Radius.circular(20);
    const inner = Radius.circular(4);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, last ? 16 : 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          borderRadius: BorderRadius.vertical(
            top: first ? outer : inner,
            bottom: last ? outer : inner,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.45,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  widthFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: failed ? colors.error : colors.secondaryContainer,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (status != null)
                            Tooltip(
                              message: status.$2,
                              excludeFromSemantics: true,
                              child: Icon(
                                status.$1,
                                semanticLabel: grade == status.$2
                                    ? null
                                    : status.$2,
                                size: 20,
                                color: foreground,
                              ),
                            ),
                          if (grade.isNotEmpty)
                            Text(
                              grade,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: foreground,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
