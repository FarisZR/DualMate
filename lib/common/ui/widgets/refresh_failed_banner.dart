import 'dart:async';

import 'package:dualmate/common/i18n/localizations.dart';
import 'package:flutter/material.dart';

/// The one way a page says that its content could not be refreshed. It takes
/// its place above the content, which stays readable, and stays until a
/// refresh succeeds.
class RefreshFailedBanner extends StatelessWidget {
  /// Shown while not null.
  final String? message;
  final bool isRetrying;
  final Future<void> Function() onRetry;

  /// An extra way out next to Retry, such as opening the schedule online.
  final ({String label, VoidCallback onPressed})? action;
  final EdgeInsetsGeometry padding;

  const RefreshFailedBanner({
    super.key,
    required this.message,
    required this.onRetry,
    this.isRetrying = false,
    this.action,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 8),
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: message == null
          ? const SizedBox(width: double.infinity)
          : _buildBanner(context, message!),
    );
  }

  Widget _buildBanner(BuildContext context, String message) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final extra = action;
    return Padding(
      padding: padding,
      child: Material(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.sync_problem_outlined,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(message, style: theme.textTheme.bodyMedium),
                      ),
                    ),
                    if (extra == null) _retryButton(context),
                  ],
                ),
                if (extra != null)
                  OverflowBar(
                    children: [
                      TextButton(
                        onPressed: extra.onPressed,
                        child: Text(extra.label),
                      ),
                      _retryButton(context),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _retryButton(BuildContext context) => TextButton(
    onPressed: isRetrying ? null : () => unawaited(onRetry()),
    child: Text(L.of(context).retry),
  );
}
