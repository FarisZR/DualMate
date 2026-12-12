import 'package:dualmate/ui/onboarding/widgets/onboarding_step_content.dart';
import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/ui/login_credentials_widget.dart';
import 'package:dualmate/ui/onboarding/viewmodels/dualis_login_view_model.dart';
import 'package:dualmate/ui/onboarding/viewmodels/onboarding_view_model_base.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:property_change_notifier/property_change_notifier.dart';

///
/// Widget which provides a username and password text field to input login
/// credentials.
///
class DualisLoginCredentialsPage extends StatefulWidget {
  @override
  _DualisLoginCredentialsPageState createState() =>
      _DualisLoginCredentialsPageState();
}

class _DualisLoginCredentialsPageState
    extends State<DualisLoginCredentialsPage> {
  final TextEditingController _usernameEditingController =
      TextEditingController();
  final TextEditingController _passwordEditingController =
      TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vm =
        PropertyChangeProvider.of<OnboardingStepViewModel, String>(context)
                ?.value
            as DualisLoginViewModel?;
    if (vm != null &&
        _usernameEditingController.text.isEmpty &&
        _passwordEditingController.text.isEmpty) {
      _usernameEditingController.text = vm.username;
      _passwordEditingController.text = vm.password;
    }
  }

  @override
  void dispose() {
    _usernameEditingController.dispose();
    _passwordEditingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PropertyChangeConsumer<OnboardingStepViewModel, String>(
        builder: (context, model, _) {
          if (model == null) return const SizedBox.shrink();
          final vm = model as DualisLoginViewModel;
          final l = L.of(context);
          return OnboardingStepContent(
            title: l.onboardingDualisPageTitle,
            description: l.onboardingDualisPageDescription,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LoginCredentialsWidget(
                  usernameEditingController: _usernameEditingController,
                  passwordEditingController: _passwordEditingController,
                  onSubmitted: () {
                    if (!vm.isLoading) _testCredentials(vm);
                  },
                ),
                const SizedBox(height: 12),
                if (vm.passwordOrUsernameWrong)
                  Text(
                    l.onboardingDualisWrongCredentials,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton.tonalIcon(
                  onPressed: vm.isLoading ? null : () => _testCredentials(vm),
                  icon: vm.isLoading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          vm.loginSuccess
                              ? Icons.check_circle_outline_rounded
                              : Icons.login_rounded,
                        ),
                  label: Text(l.onboardingDualisTestButton),
                ),
              ],
            ),
          );
        },
      );

  Future _testCredentials(DualisLoginViewModel viewModel) async {
    await viewModel.testCredentials(
      _usernameEditingController.text,
      _passwordEditingController.text,
    );

    if (viewModel.loginSuccess) {
      TextInput.finishAutofillContext(shouldSave: true);
    }
  }
}
