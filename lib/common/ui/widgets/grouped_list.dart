import 'package:flutter/material.dart';

/// Connected list tiles with a rounded group outline and narrow inner gaps.
class GroupedList extends StatelessWidget {
  const GroupedList({
    super.key,
    this.title,
    this.trailing,
    this.color,
    required this.children,
  });

  final String? title;
  final Widget? trailing;

  /// Row color; pass the sheet card color when the group sits on a sheet.
  final Color? color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const outer = Radius.circular(20);
    const inner = Radius.circular(4);
    return ListTileTheme.merge(
      iconColor: colors.primary,
      minTileHeight: 64,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      subtitleTextStyle: theme.textTheme.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title!,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0) const SizedBox(height: 2),
            Material(
              color: color ?? colors.surfaceContainer,
              borderRadius: BorderRadius.vertical(
                top: index == 0 ? outer : inner,
                bottom: index == children.length - 1 ? outer : inner,
              ),
              clipBehavior: Clip.antiAlias,
              child: children[index],
            ),
          ],
        ],
      ),
    );
  }
}
