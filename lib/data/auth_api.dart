import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'token_storage.dart';

const String networkErrorMessage = '서버에 연결할 수 없습니다';
const String loginFallbackMessage = '이메일 또는 비밀번호를 확인해 주세요';
const String emailEmptyMessage = '이메일을 입력해 주세요';
const String emailFormatMessage = '이메일 형식을 확인해 주세요';
const String passwordEmptyMessage = '비밀번호를 입력해 주세요';
const Duration logoutTimeout = Duration(seconds: 5);

final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

class LoginException implements Exception {
  const LoginException(this.message);

  /// Shown verbatim on the login screen.
  final String message;

  @override
  String toString() => 'LoginException: $message';
}

/// App-side check before any request. Returns the message to show, or null.
String? validateLoginInput(String email, String password) {
  final trimmed = email.trim();
  if (trimmed.isEmpty) return emailEmptyMessage;
  if (!_emailPattern.hasMatch(trimmed)) return emailFormatMessage;
  if (password.isEmpty) return passwordEmptyMessage;
  return null;
}

/// Message for a non-2xx login response.
String loginErrorMessage(int statusCode, String body) {
  try {
    final payload = jsonDecode(body);
    if (payload is Map) {
      final detail = payload['detail'];
      if (detail is String) return detail;
    }
  } on FormatException {
    // Not JSON (proxy error page etc.): fall through to the status code.
  }
  return statusCode >= 500 ? networkErrorMessage : loginFallbackMessage;
}

/// Throws [FormatException] unless both tokens are non-empty strings.
AuthTokens parseLoginTokens(String body) {
  final payload = jsonDecode(body);
  final tokens = _tokenPair(payload is Map ? payload['tokens'] : null);
  if (tokens != null) return tokens;
  throw const FormatException('login response has no token pair');
}

/// Reads the un-nested pair of a refresh response.
/// Throws [FormatException] unless both tokens are non-empty strings.
AuthTokens parseRefreshTokens(String body) {
  final tokens = _tokenPair(jsonDecode(body));
  if (tokens != null) return tokens;
  throw const FormatException('refresh response has no token pair');
}

AuthTokens? _tokenPair(Object? source) {
  if (source is! Map) return null;
  final access = source['access_token'];
  final refresh = source['refresh_token'];
  if (access is String &&
      access.isNotEmpty &&
      refresh is String &&
      refresh.isNotEmpty) {
    return AuthTokens(accessToken: access, refreshToken: refresh);
  }
  return null;
}

class AuthApi {
  AuthApi({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  /// Does not validate; callers run [validateLoginInput] first.
  /// Every failure surfaces as [LoginException].
  Future<AuthTokens> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.postJson('auth/login', {
        'email': email.trim(),
        'password': password,
      });
      return parseLoginTokens(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } on ApiException catch (e) {
      throw LoginException(loginErrorMessage(e.statusCode, e.body));
    } on http.ClientException {
      throw const LoginException(networkErrorMessage);
    } on TimeoutException {
      throw const LoginException(networkErrorMessage);
    } on FormatException {
      throw const LoginException(loginFallbackMessage);
    }
  }

  /// Revokes the refresh token on the server. Never throws; false on failure.
  Future<bool> logout({required String refreshToken}) async {
    try {
      await _client.postJson(
        'auth/logout',
        {'refresh_token': refreshToken},
        timeout: logoutTimeout,
      );
      return true;
    } on Exception catch (e) {
      debugPrint('server logout failed: $e');
      return false;
    }
  }
}
