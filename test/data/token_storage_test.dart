import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/data/token_storage.dart';

import '../support/fake_token_storage.dart';

const _tokens = AuthTokens(accessToken: 'access-1', refreshToken: 'refresh-1');

class _UnreadableStorage extends FlutterSecureStorage {
  const _UnreadableStorage();

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw PlatformException(
    code: 'Exception',
    message: 'java.security.InvalidKeyException: Failed to unwrap key',
  );
}

void contract(String name, TokenStorage Function() create) {
  group('$name contract', () {
    test('reads null when nothing is stored', () async {
      expect(await create().read(), isNull);
    });

    test('reads back what was written', () async {
      final storage = create();
      await storage.write(_tokens);
      expect(await storage.read(), _tokens);
    });

    test('reads null after clear', () async {
      final storage = create();
      await storage.write(_tokens);
      await storage.clear();
      expect(await storage.read(), isNull);
    });
  });
}

void main() {
  late Map<String, String> backing;

  setUp(() {
    backing = {};
    FlutterSecureStorage.setMockInitialValues(backing);
  });

  contract('SecureTokenStorage', () => SecureTokenStorage());

  final fake = FakeTokenStorage();
  contract('FakeTokenStorage', () => fake..clear());

  group('SecureTokenStorage', () {
    test(
      'a new instance reads what an earlier one wrote (app restart)',
      () async {
        await SecureTokenStorage().write(_tokens);

        expect(await SecureTokenStorage().read(), _tokens);
      },
    );

    test('treats a half-written pair as logged out and wipes it', () async {
      await SecureTokenStorage().write(_tokens);
      backing.remove(SecureTokenStorage.refreshTokenKey);

      expect(await SecureTokenStorage().read(), isNull);
      expect(backing, isEmpty);
    });

    test('treats an unreadable store as logged out and wipes it', () async {
      backing[SecureTokenStorage.accessTokenKey] = 'stale-access';
      backing[SecureTokenStorage.refreshTokenKey] = 'stale-refresh';

      expect(
        await SecureTokenStorage(storage: const _UnreadableStorage()).read(),
        isNull,
      );
      expect(backing, isEmpty);
    });
  });
}
