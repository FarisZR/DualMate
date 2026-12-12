import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/motion.dart';
import 'package:flutter/material.dart';

class ErrorDisplay extends StatelessWidget {
  final bool show;

  const ErrorDisplay({super.key, required this.show});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: AnimatedSwitcher(
          duration: contentTransitionDuration(context),
          child: show
              ? SafeArea(
                  minimum: const EdgeInsets.all(12),
                  child: Semantics(
                    liveRegion: true,
                    child: Material(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.wifi_off_rounded,
                              color: colors.onErrorContainer,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                L.of(context).noConnectionMessage,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: colors.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
