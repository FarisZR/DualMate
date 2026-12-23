import 'package:flutter/material.dart';

class TimetableModuleTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool selected;
  final bool first;
  final bool last;
  final ValueChanged<bool> onChanged;
  const TimetableModuleTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.selected,
    this.first = true,
    this.last = true,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const outer = Radius.circular(20);
    const inner = Radius.circular(4);
    final semanticsLabel = subtitle == null ? title : '$title, $subtitle';
    return Semantics(
      label: semanticsLabel,
      checked: selected,
      enabled: true,
      child: Material(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.vertical(
          top: first ? outer : inner,
          bottom: last ? outer : inner,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onChanged(!selected),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                Expanded(
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                ExcludeSemantics(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: Icon(
                      selected
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      key: ValueKey(selected),
                      color: selected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
