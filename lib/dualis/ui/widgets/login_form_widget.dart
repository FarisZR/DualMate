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
  _LoginFormState createState() => _LoginFormState(
    onLogin,
    title,
    loginFailedText,
    onLoadCredentials,
    onSaveCredentials,
    onClearCredentials,
    getDoSaveCredentials,
  );
}

class _LoginFormState extends State<LoginForm> {
  final OnLogin _onLogin;
  final OnLoadCredentials _onLoadCredentials;
  final OnSaveCredentials _onSaveCredentials;
  final OnClearCredentials _onClearCredentials;
  final GetDoSaveCredentials _getDoSaveCredentials;
  final Widget _title;

  final String _loginFailedText;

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

  _LoginFormState(
    this._onLogin,
    this._title,
    this._loginFailedText,
    this._onLoadCredentials,
    this._onSaveCredentials,
    this._onClearCredentials,
    this._getDoSaveCredentials,
  );

  @override
  void initState() {
    super.initState();

    _getDoSaveCredentials().then((value) {
      if (!mounted) return;
      setState(() {
        _storeCredentials = value;
      });

      _onLoadCredentials().then((value) {
        if (!mounted) return;
        _usernameEditingController.text = value.username;
        _passwordEditingController.text = value.password;

        setState(() {
          // Saved credentials can arrive after an early Login tap; keep an
          // error only for a field that is still empty.
          _usernameMissing &= value.username.trim().isEmpty;
          _passwordMissing &= value.password.isEmpty;
        });
      });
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
        Padding(padding: const EdgeInsets.fromLTRB(0, 0, 0, 24), child: _title),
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
                  hintText: L.of(context).loginUsername,
                  icon: Icon(Icons.alternate_email),
                  errorText: _usernameMissing
                      ? L.of(context).loginUsernameRequired
                      : null,
                ),
              ),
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
                onSubmitted: (_) {
                  if (!_isLoading) loginButtonPressed();
                },
                autofillHints: const [
                  AutofillHints.password,
                  'dualis.dhbw.de',
                  'https://dualis.dhbw.de/',
                ],
                decoration: InputDecoration(
                  enabled: !_isLoading,
                  hintText: L.of(context).loginPassword,
                  icon: Icon(Icons.lock_outline),
                  errorText: _passwordMissing
                      ? L.of(context).loginPasswordRequired
                      : _loginFailed
                      ? _loginFailedText
                      : null,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 24, 0, 0),
          child: CheckboxListTile(
            controlAffinity: ListTileControlAffinity.trailing,
            dense: true,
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
        Container(
          height: 80,
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 24, 0, 0),
              child: _isLoading
                  ? const CircularProgressIndicator()
                  : TextButton.icon(
                      onPressed: () async {
                        await loginButtonPressed();
                      },
                      icon: Icon(Icons.chevron_right),
                      label: Text(L.of(context).loginButton.toUpperCase()),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Future loginButtonPressed() async {
    // Mark every missing field instead of sending blank credentials.
    final usernameMissing = _usernameEditingController.text.trim().isEmpty;
    final passwordMissing = _passwordEditingController.text.isEmpty;
    if (usernameMissing || passwordMissing) {
      setState(() {
        _usernameMissing = usernameMissing;
        _passwordMissing = passwordMissing;
        _loginFailed = false;
      });
      (usernameMissing ? _usernameFocusNode : _passwordFocusNode)
          .requestFocus();
      return;
    }

    setState(() {
      _isLoading = true;
      _usernameMissing = false;
      _passwordMissing = false;
    });

    if (!_storeCredentials) {
      await _onClearCredentials();
    }

    var credentials = Credentials(
      _usernameEditingController.text,
      _passwordEditingController.text,
    );

    bool loginSuccess = await _onLogin(credentials);

    if (loginSuccess) {
      TextInput.finishAutofillContext(shouldSave: true);
      if (_storeCredentials) {
        await _onSaveCredentials(credentials);
      }
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _loginFailed = !loginSuccess;
    });
  }
}
