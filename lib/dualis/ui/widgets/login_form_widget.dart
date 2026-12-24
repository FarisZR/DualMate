import 'package:dualmate/common/i18n/localizations.dart';
import 'package:dualmate/dualis/model/credentials.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef OnLogin = Future<bool> Function(Credentials credentials);
typedef OnLoadCredentials = Future<Credentials> Function();
typedef OnSaveCredentials = Future<void> Function(Credentials credentials);
typedef OnClearCredentials = Future<void> Function();
typedef GetDoSaveCredentials = Future<bool> Function();

class LoginForm extends StatefulWidget {
  final OnLogin onLogin;
  final OnLoadCredentials onLoadCredentials;
  final OnSaveCredentials onSaveCredentials;
  final OnClearCredentials onClearCredentials;
  final GetDoSaveCredentials getDoSaveCredentials;

  final Widget title;
  final String loginFailedText;

  const LoginForm({
    Key? key,
    required this.onLogin,
    required this.title,
    required this.loginFailedText,
    required this.onLoadCredentials,
    required this.onSaveCredentials,
    required this.onClearCredentials,
    required this.getDoSaveCredentials,
  }) : super(key: key);

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  bool _storeCredentials = false;
  bool _loginFailed = false;
  bool _isLoading = false;
  bool _usernameMissing = false;
  bool _passwordMissing = false;

  final FocusNode _usernameFocusNode = FocusNode();
  final FocusNode _passwordFocusNode = FocusNode();

  final TextEditingController _usernameEditingController =
      TextEditingController();
  final TextEditingController _passwordEditingController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  Future<void> _loadSavedCredentials() async {
    final remember = await widget.getDoSaveCredentials();
    if (!mounted) return;
    if (_storeCredentials != remember) {
      setState(() => _storeCredentials = remember);
    }

    final saved = await widget.onLoadCredentials();
    if (!mounted) return;
    _usernameEditingController.text = saved.username;
    _passwordEditingController.text = saved.password;
    if (!_usernameMissing && !_passwordMissing) return;
    setState(() {
      _usernameMissing &= Credentials.isUsernameMissing(saved.username);
      _passwordMissing &= Credentials.isPasswordMissing(saved.password);
    });
  }

  @override
  void dispose() {
    _usernameFocusNode.dispose();
    _passwordFocusNode.dispose();
    _usernameEditingController.dispose();
    _passwordEditingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
          child: widget.title,
        ),
        AutofillGroup(
          // Only a successful login should offer to save credentials.
          onDisposeAction: AutofillContextAction.cancel,
          child: Column(
            children: <Widget>[
              TextField(
                controller: _usernameEditingController,
                focusNode: _usernameFocusNode,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_usernameMissing) {
                    setState(() => _usernameMissing = false);
                  }
                },
                autofillHints: const [
                  AutofillHints.username,
                  'dualis.dhbw.de',
                  'https://dualis.dhbw.de/',
                ],
                decoration: InputDecoration(
                  enabled: !_isLoading,
                  labelText: L.of(context).loginUsername,
                  prefixIcon: const Icon(Icons.alternate_email),
                  errorText: _usernameMissing
                      ? L.of(context).loginUsernameRequired
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordEditingController,
                focusNode: _passwordFocusNode,
                obscureText: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_passwordMissing || _loginFailed) {
                    setState(() {
                      _passwordMissing = false;
                      _loginFailed = false;
                    });
                  }
                },
                onSubmitted: (_) => _submit(),
                autofillHints: const [
                  AutofillHints.password,
                  'dualis.dhbw.de',
                  'https://dualis.dhbw.de/',
                ],
                decoration: InputDecoration(
                  enabled: !_isLoading,
                  labelText: L.of(context).loginPassword,
                  prefixIcon: const Icon(Icons.lock_outline),
                  errorText: _passwordMissing
                      ? L.of(context).loginPasswordRequired
                      : _loginFailed
                      ? widget.loginFailedText
                      : null,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CheckboxListTile(
            controlAffinity: ListTileControlAffinity.trailing,
            contentPadding: EdgeInsets.zero,
            title: Text(L.of(context).dualisStoreCredentials),
            onChanged: (bool? value) {
              if (value == null) return;
              setState(() {
                _storeCredentials = value;
              });
            },
            value: _storeCredentials,
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: _isLoading ? null : _submit,
            child: _isLoading
                ? SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: L.of(context).loading,
                    ),
                  )
                : Text(L.of(context).loginButton),
          ),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_isLoading) return;

    final credentials = Credentials(
      _usernameEditingController.text,
      _passwordEditingController.text,
    );
    final usernameMissing = Credentials.isUsernameMissing(credentials.username);
    final passwordMissing = Credentials.isPasswordMissing(credentials.password);
    setState(() {
      _usernameMissing = usernameMissing;
      _passwordMissing = passwordMissing;
      _loginFailed = false;
      _isLoading = !usernameMissing && !passwordMissing;
    });
    if (!_isLoading) {
      (usernameMissing ? _usernameFocusNode : _passwordFocusNode)
          .requestFocus();
      return;
    }

    if (!_storeCredentials) await widget.onClearCredentials();
    final loginSuccess = await widget.onLogin(credentials);
    if (loginSuccess) {
      TextInput.finishAutofillContext(shouldSave: true);
      if (_storeCredentials) await widget.onSaveCredentials(credentials);
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _loginFailed = !loginSuccess;
    });
  }
}
