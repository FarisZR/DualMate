import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/common/ui/text_styles.dart';
import 'package:dualmate/dualis/ui/viewmodels/study_grades_view_model.dart';
import 'package:dualmate/dualis/ui/widgets/login_form_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class DualisLoginPage extends StatelessWidget {
  const DualisLoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<StudyGradesViewModel>(context, listen: false);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: LoginForm(
            loginFailedText: L.of(context).dualisLoginFailed,
            title: Text(
              L.of(context).dualisLogin,
              style: sectionTitleStyle(context),
            ),
            onLogin: model.login,
            onLoadCredentials: model.loadCredentials,
            onSaveCredentials: model.saveCredentials,
            onClearCredentials: model.clearCredentials,
            getDoSaveCredentials: model.getDoSaveCredentials,
          ),
        ),
      ),
    );
  }
}
