import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'auth_api.dart';
import 'token_storage.dart';

enum RefreshResult { refreshed, rejected, transient }

/// A 401 that could not be settled: the refresh failed for a passing reason,
/// or the session changed while the request was running. Never means "log out".
class SessionUnavailableException implements Exception {
  const SessionUnavailableException(this.path);

  final String path;

  @override
  String toString() => 'SessionUnavailableException: $path';
}

/// Sends Bearer requests and settles a 401 with one refresh and one retry.
///
/// An ApiException(401) leaving this class means the session is really over.
class AuthSession {
  AuthSession({ApiClient? client, TokenStorage? tokenStorage})
      : _client = client ?? ApiClient(),
        _tokenStorage = tokenStorage;

  final ApiClient _client;
  final TokenStorage? _tokenStorage;

  // Bumped by close() and open(); a request only acts within its own value.
  int _generation = 0;
  bool _closed = false;

  /// The refresh every concurrent 401 waits on.
  Future<RefreshResult>? _refreshing;

  /// The latest token write, including the clear after a failed one.
  Future<RefreshResult>? _saving;

  /// A pair that could not be stored. Kept only so close() can hand it to the
  /// server logout; never used on a request.
  AuthTokens? _unsaved;

  Future<http.Response> get(String path) {
    return _send(path, (token) => _client.get(path, bearerToken: token));
  }

  Future<http.Response> postJson(String path, Map<String, Object?> body) {
    return _send(
      path,
      (token) => _client.postJson(path, body, bearerToken: token),
    );
  }

  /// Stops refreshing and drops any refresh in flight. Returns the tokens to
  /// revoke on the server: the pair that could not be stored if there is one,
  /// else the stored pair (null when none or unreadable). Never throws.
  Future<AuthTokens?> close() async {
    // All three must happen before the first await.
    _closed = true;
    _generation++;
    _refreshing = null;

    final saving = _saving;
    if (saving != null) await saving;

    final unsaved = _unsaved;
    _unsaved = null;
    if (unsaved != null) return unsaved;

    try {
      return await _tokenStorage?.read();
    } catch (e) {
      debugPrint('token read failed: $e');
      return null;
    }
  }

  /// Starts a new session after a login stored its tokens.
  void open() {
    _closed = false;
    _unsaved = null;
    _generation++;
  }

  bool _isStale(int generation) => _closed || generation != _generation;

  void _ensureCurrent(int generation, String path) {
    if (_isStale(generation)) throw SessionUnavailableException(path);
  }

  Future<http.Response> _send(
    String path,
    Future<http.Response> Function(String? token) request,
  ) async {
    final generation = _generation;
    // Read on every request so a fresh login is picked up.
    final token = (await _tokenStorage?.read())?.accessToken;
    try {
      return await request(token);
    } on ApiException catch (e) {
      if (e.statusCode != 401) rethrow;
      _ensureCurrent(generation, path);

      final result = await _refresh(token);
      _ensureCurrent(generation, path);
      switch (result) {
        case RefreshResult.rejected:
          rethrow;
        case RefreshResult.transient:
          throw SessionUnavailableException(path);
        case RefreshResult.refreshed:
          break;
      }
    }

    final renewed = (await _tokenStorage?.read())?.accessToken;
    _ensureCurrent(generation, path);
    try {
      return await request(renewed);
    } on ApiException catch (e) {
      if (e.statusCode == 401) _ensureCurrent(generation, path);
      rethrow;
    }
  }

  /// Joins the refresh in flight, or starts one. [usedToken] is the access
  /// token of the request that got the 401.
  Future<RefreshResult> _refresh(String? usedToken) {
    final running = _refreshing;
    if (running != null) return running;

    late final Future<RefreshResult> started;
    started = _runRefresh(usedToken, _generation).whenComplete(() {
      // A closed session's refresh must not drop the new session's one.
      if (identical(_refreshing, started)) _refreshing = null;
    });
    return _refreshing = started;
  }

  Future<RefreshResult> _runRefresh(String? usedToken, int generation) async {
    try {
      return await _exchange(usedToken, generation);
    } catch (e) {
      debugPrint('token refresh failed: $e');
      return RefreshResult.transient;
    }
  }

  Future<RefreshResult> _exchange(String? usedToken, int generation) async {
    final storage = _tokenStorage;
    if (_unsaved != null || storage == null) return RefreshResult.rejected;

    final stored = await storage.read();
    if (_isStale(generation)) return RefreshResult.transient;
    if (stored == null || stored.refreshToken.isEmpty) {
      return RefreshResult.rejected;
    }
    // Already replaced: spending the new refresh token would be wasted.
    if (stored.accessToken != usedToken) return RefreshResult.refreshed;

    final http.Response response;
    try {
      response = await _client.postJson(
        'auth/refresh',
        {'refresh_token': stored.refreshToken},
      );
    } on ApiException catch (e) {
      if (e.statusCode != 401 || _isStale(generation)) {
        return RefreshResult.transient;
      }
      final latest = await storage.read();
      final replaced = latest != null &&
          latest.refreshToken.isNotEmpty &&
          latest.refreshToken != stored.refreshToken;
      return replaced ? RefreshResult.refreshed : RefreshResult.rejected;
    }

    if (_isStale(generation)) return RefreshResult.transient;
    final next = parseRefreshTokens(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    return _saving = _save(storage, next);
  }

  /// Never throws. A pair that cannot be stored ends the session.
  Future<RefreshResult> _save(TokenStorage storage, AuthTokens next) async {
    try {
      await storage.write(next);
      return RefreshResult.refreshed;
    } catch (e) {
      debugPrint('token write failed: $e');
      _unsaved = next;
      // Clear now: a spent refresh token left behind would end every session
      // of the account if it were sent again.
      try {
        await storage.clear();
      } catch (e) {
        debugPrint('token clear failed: $e');
      }
      return RefreshResult.rejected;
    }
  }
}
