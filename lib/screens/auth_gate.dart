import 'dart:async';

import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/auth_api.dart';
import '../data/scores_api.dart';
import '../data/token_storage.dart';
import '../services/score_image_cache_service.dart';
import 'login_screen.dart';
import 'root_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.tokenStorage, this.apiClient, this.prefetch});

  final TokenStorage? tokenStorage;
  final ApiClient? apiClient;
  final ScorePrefetcher? prefetch;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

enum _AuthStatus { checking, loggedOut, loggedIn }

class _AuthGateState extends State<AuthGate> {
  late final TokenStorage _tokenStorage;
  late final ScoresApi _scoresApi;
  late final AuthApi _authApi;

  _AuthStatus _status = _AuthStatus.checking;
  // Bumped on every login so the list state is rebuilt from scratch.
  int _session = 0;
  bool _signingOut = false;

  @override
  void initState() {
    super.initState();
    _tokenStorage = widget.tokenStorage ?? SecureTokenStorage();
    final client = widget.apiClient ?? ApiClient();
    _scoresApi = ScoresApi(client: client, tokenStorage: _tokenStorage);
    _authApi = AuthApi(client: client);
    _restoreSession();
  }

  Future<AuthTokens?> _readTokens() async {
    try {
      return await _tokenStorage.read();
    } catch (e) {
      debugPrint('token read failed: $e');
      return null;
    }
  }

  Future<void> _restoreSession() async {
    final tokens = await _readTokens();
    if (!mounted) return;
    setState(() {
      _status =
          tokens == null ? _AuthStatus.loggedOut : _AuthStatus.loggedIn;
    });
  }

  void _handleLoggedIn() {
    setState(() {
      _session++;
      _status = _AuthStatus.loggedIn;
    });
  }

  /// Shared by the logout button and a 401 on the list. A failed server call
  /// does not keep the user logged in.
  Future<void> _signOut() async {
    if (_signingOut) return;
    _signingOut = true;

    final tokens = await _readTokens();
    if (tokens != null) {
      await _authApi.logout(refreshToken: tokens.refreshToken);
    }
    try {
      await _tokenStorage.clear();
    } catch (e) {
      debugPrint('token clear failed: $e');
    }

    _signingOut = false;
    if (mounted) setState(() => _status = _AuthStatus.loggedOut);
  }

  @override
  Widget build(BuildContext context) {
    switch (_status) {
      case _AuthStatus.checking:
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      case _AuthStatus.loggedOut:
        return LoginScreen(
          authApi: _authApi,
          tokenStorage: _tokenStorage,
          onLoggedIn: _handleLoggedIn,
        );
      case _AuthStatus.loggedIn:
        return RootScreen(
          key: ValueKey(_session),
          scoresApi: _scoresApi,
          onLogout: _signOut,
          onUnauthorized: () => unawaited(_signOut()),
          prefetch: widget.prefetch ?? ScoreImageCacheService.prefetchUrls,
        );
    }
  }
}
