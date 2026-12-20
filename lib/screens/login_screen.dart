import 'package:flutter/material.dart';

import '../data/auth_api.dart';
import '../data/token_storage.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authApi,
    required this.tokenStorage,
    required this.onLoggedIn,
  });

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
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: LoginScreen.emailFieldKey,
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: '이메일'),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: LoginScreen.passwordFieldKey,
                  controller: _password,
                  obscureText: true,
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(labelText: '비밀번호'),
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
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
