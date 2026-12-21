import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/data/team_storage.dart';
import 'package:hymn_app/models/team_summary.dart';

import '../support/fake_team_storage.dart';

const _t1 = TeamSummary(
  id: 't1',
  name: '찬양팀',
  churchId: 'c1',
  churchName: '은혜교회',
  role: 'member',
);
const _t2 = TeamSummary(
  id: 't2',
  name: '청년부',
  churchId: 'c2',
  churchName: '사랑교회',
  role: 'leader',
);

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

void contract(String name, TeamStorage Function() create) {
  group('$name contract', () {
    test('AC-7 reads null when nothing is stored', () async {
      expect(await create().read(), isNull);
    });

    test('AC-7 reads back what was written', () async {
      final storage = create();
      await storage.write(_t1);
      expect(await storage.read(), _t1);
    });

    test('AC-7 a second write replaces the first', () async {
      final storage = create();
      await storage.write(_t1);
      await storage.write(_t2);
      expect(await storage.read(), _t2);
    });

    test('AC-7 reads null after clear', () async {
      final storage = create();
      await storage.write(_t1);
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

  contract('SecureTeamStorage', () => SecureTeamStorage());

  final fake = FakeTeamStorage();
  contract('FakeTeamStorage', () => fake..clear());

  group('SecureTeamStorage', () {
    test('AC-7 stores the team as JSON under team.current', () async {
      expect(SecureTeamStorage.currentTeamKey, 'team.current');

      await SecureTeamStorage().write(_t2);

      expect(backing.keys, [SecureTeamStorage.currentTeamKey]);
      expect(jsonDecode(backing[SecureTeamStorage.currentTeamKey]!), {
        'id': 't2',
        'name': '청년부',
        'church_id': 'c2',
        'church_name': '사랑교회',
        'role': 'leader',
      });
    });

    test('AC-7 a new instance reads what an earlier one wrote (restart)',
        () async {
      await SecureTeamStorage().write(_t1);

      expect(await SecureTeamStorage().read(), _t1);
    });

    test('AC-7 clear removes the key', () async {
      await SecureTeamStorage().write(_t1);
      await SecureTeamStorage().clear();

      expect(backing.containsKey(SecureTeamStorage.currentTeamKey), isFalse);
    });

    test('AC-7 undecodable JSON reads null and deletes the key', () async {
      backing[SecureTeamStorage.currentTeamKey] = 'not json {';

      expect(await SecureTeamStorage().read(), isNull);
      expect(backing.containsKey(SecureTeamStorage.currentTeamKey), isFalse);
    });

    test('AC-7 JSON that is not a valid team reads null', () async {
      backing[SecureTeamStorage.currentTeamKey] = '{"id":"t1"}';

      expect(await SecureTeamStorage().read(), isNull);
    });

    test('AC-7 an unreadable store reads null and deletes the key', () async {
      backing[SecureTeamStorage.currentTeamKey] = jsonEncode(_t1.toJson());

      expect(
        await SecureTeamStorage(storage: const _UnreadableStorage()).read(),
        isNull,
      );
      expect(backing.containsKey(SecureTeamStorage.currentTeamKey), isFalse);
    });

    test('AC-7 does not touch the auth token keys', () async {
      backing['auth.access_token'] = 'a';
      backing['auth.refresh_token'] = 'r';

      await SecureTeamStorage().write(_t1);
      await SecureTeamStorage().clear();

      expect(backing, {'auth.access_token': 'a', 'auth.refresh_token': 'r'});
    });
  });
}
