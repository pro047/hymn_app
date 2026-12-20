import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

@immutable
class AuthTokens {
  const AuthTokens({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;

  @override
  bool operator ==(Object other) =>
      other is AuthTokens &&
      other.accessToken == accessToken &&
      other.refreshToken == refreshToken;

  @override
  int get hashCode => Object.hash(accessToken, refreshToken);
}

abstract class TokenStorage {
  /// Returns null when logged out, including when the stored pair is
  /// incomplete or cannot be decrypted.
  Future<AuthTokens?> read();

  Future<void> write(AuthTokens tokens);

  Future<void> clear();
}

class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const accessTokenKey = 'auth.access_token';
  static const refreshTokenKey = 'auth.refresh_token';

  final FlutterSecureStorage _storage;

  @override
  Future<AuthTokens?> read() async {
    String? access;
    String? refresh;
    try {
      access = await _storage.read(key: accessTokenKey);
      refresh = await _storage.read(key: refreshTokenKey);
    } catch (e) {
      // Android can lose the key after a backup restore or reinstall
      // (InvalidKeyException); a crash here would block app start.
      debugPrint('token storage unreadable: $e');
      await _clearQuietly();
      return null;
    }

    if (access == null && refresh == null) return null;
    if (access == null || refresh == null) {
      await _clearQuietly();
      return null;
    }
    return AuthTokens(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<void> write(AuthTokens tokens) async {
    await _storage.write(key: accessTokenKey, value: tokens.accessToken);
    await _storage.write(key: refreshTokenKey, value: tokens.refreshToken);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: accessTokenKey);
    await _storage.delete(key: refreshTokenKey);
  }

  Future<void> _clearQuietly() async {
    try {
      await clear();
    } catch (e) {
      debugPrint('token storage clear failed: $e');
    }
  }
}
