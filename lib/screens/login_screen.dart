import 'package:flutter/material.dart';

import '../data/auth_api.dart';
import '../data/token_storage.dart';
import '../theme/app_theme.dart';
import '../widgets/labeled_text_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authApi,
    required this.tokenStorage,
    required this.onLoggedIn,
  });

  static const Key panelKey = Key('login-panel');
  static const Key emailFieldKey = Key('login-email');
  static const Key passwordFieldKey = Key('login-password');
  static const Key submitButtonKey = Key('login-submit');
  static const Key errorTextKey = Key('login-error');

  final AuthApi authApi;
  final TokenStorage tokenStorage;
  final VoidCallback onLoggedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;

    final invalid = validateLoginInput(_email.text, _password.text);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final tokens = await widget.authApi.login(
        email: _email.text,
        password: _password.text,
      );
      await widget.tokenStorage.write(tokens);
      widget.onLoggedIn();
    } on LoginException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      // Secure storage can fail to write.
      debugPrint('login failed: $e');
      if (mounted) setState(() => _error = loginFallbackMessage);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            // Fills the width, so a drag beside the panel scrolls too.
            child: Center(
              child: Container(
                key: LoginScreen.panelKey,
                constraints: const BoxConstraints(maxWidth: 400),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: AppRadius.panel,
                  border: Border.all(color: AppColors.line),
                ),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LabeledTextField(
                        label: '이메일',
                        fieldKey: LoginScreen.emailFieldKey,
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        autofillHints: const [
                          AutofillHints.username,
                          AutofillHints.email,
                        ],
                      ),
                      const SizedBox(height: 16),
                      LabeledTextField(
                        label: '비밀번호',
                        fieldKey: LoginScreen.passwordFieldKey,
                        controller: _password,
                        obscureText: true,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        key: LoginScreen.submitButtonKey,
                        onPressed: _submitting ? null : _submit,
                        child: const Text('로그인'),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          error,
                          key: LoginScreen.errorTextKey,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
