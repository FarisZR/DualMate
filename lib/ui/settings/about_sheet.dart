import 'package:dualmate/common/application_constants.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/widgets/app_mark.dart';
import 'package:dualmate/common/ui/widgets/grouped_list.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> showAboutSheet(BuildContext context) {
  final version = ApplicationVersion;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) {
      final theme = Theme.of(context);
      final l = L.of(context);
      final material = MaterialLocalizations.of(context);
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            children: [
              const AppMark(size: 80),
              const SizedBox(height: 12),
              Semantics(
                header: true,
                child: Text(
                  l.applicationName,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                version,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 20,
                ),
                child: Text(
                  l.applicationLegalese,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              GroupedList(
                children: [
                  ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: Text(l.settingsPrivacyPolicy),
                    trailing: const Icon(Icons.open_in_new_rounded),
                    onTap: () =>
                        launchUrl(Uri.parse(ApplicationPrivacyPolicyUrl)),
                  ),
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(material.viewLicensesButtonLabel),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: l.applicationName,
                      applicationVersion: version,
                      applicationIcon: const AppMark(size: 72),
                      applicationLegalese: l.applicationLegalese,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(material.closeButtonLabel),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
