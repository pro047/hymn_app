import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/auth_session.dart';
import 'package:hymn_app/data/team_api.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/team_summary.dart';

import '../support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';
const _tokens = AuthTokens(accessToken: 'a', refreshToken: 'r');

const _t1Json = <String, Object?>{
  'id': 't1',
  'name': '찬양팀',
  'church_id': 'c1',
  'church_name': '은혜교회',
  'role': 'member',
};
const _t2Json = <String, Object?>{
  'id': 't2',
  'name': '청년부',
  'church_id': 'c2',
  'church_name': '사랑교회',
  'role': 'leader',
};
const _t2 = TeamSummary(
  id: 't2',
  name: '청년부',
  churchId: 'c2',
  churchName: '사랑교회',
  role: 'leader',
);

http.Response _json(Object payload, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(payload)),
      status,
      headers: {'content-type': 'application/json'},
    );

class _Recorder {
  _Recorder(this.handler, {Duration timeout = ApiClient.defaultTimeout})
      : _timeout = timeout;

  final Future<http.Response> Function(http.Request request) handler;
  final Duration _timeout;
  final List<http.Request> requests = [];

  TeamApi api({TokenStorage? storage}) => TeamApi(
        client: ApiClient(
          baseUrl: _baseUrl,
          timeout: _timeout,
          httpClient: MockClient((request) {
            requests.add(request);
            return handler(request);
          }),
        ),
        tokenStorage: storage ?? FakeTokenStorage(initial: _tokens),
      );
}

void main() {
  test('AC-16 AC-14 message constants', () {
    expect(alreadyMemberMessage, '이미 속한 팀입니다.');
    expect(joinCodeEmptyMessage, '초대 코드를 입력해 주세요');
  });

  group('parseTeams', () {
    test('AC-1 reads a list of teams in order', () {
      final teams = parseTeams(jsonEncode([_t1Json, _t2Json]));

      expect(teams.map((t) => t.id), ['t1', 't2']);
      expect(teams.last, _t2);
    });

    test('AC-18 an empty list is an empty result', () {
      expect(parseTeams('[]'), isEmpty);
    });

    test('AC-1 accepts church_name ""', () {
      final teams = parseTeams(jsonEncode([
        Map<String, Object?>.of(_t1Json)..['church_name'] = '',
      ]));

      expect(teams.single.churchName, '');
    });

    test('AC-1 a non-list body throws FormatException', () {
      expect(() => parseTeams(jsonEncode({'data': [_t1Json]})),
          throwsFormatException);
    });

    test('AC-1 an item without id throws FormatException', () {
      expect(
        () => parseTeams(jsonEncode([
          _t1Json,
          Map<String, Object?>.of(_t2Json)..remove('id'),
        ])),
        throwsFormatException,
      );
    });

    test('AC-1 a non-map item throws FormatException', () {
      expect(() => parseTeams(jsonEncode(['t1'])), throwsFormatException);
    });

    test('AC-1 a body that is not JSON throws FormatException', () {
      expect(() => parseTeams('<html>'), throwsFormatException);
    });
  });

  group('validateJoinCode (D:48 yes)', () {
    test('AC-14 an empty code returns the empty-code message', () {
      expect(validateJoinCode(''), joinCodeEmptyMessage);
    });

    test('AC-14 a blank code returns the empty-code message', () {
      expect(validateJoinCode('   '), joinCodeEmptyMessage);
      expect(validateJoinCode('\t\n'), joinCodeEmptyMessage);
    });

    test('AC-14 a non-blank code may be sent', () {
      expect(validateJoinCode('abc'), isNull);
      expect(validateJoinCode(' abc '), isNull);
    });
  });

  group('TeamApi.fetchTeams', () {
    test('AC-1 sends GET base/teams with Bearer and parses the list',
        () async {
      final r = _Recorder((_) async => _json([_t1Json, _t2Json]));

      final teams = await r.api().fetchTeams();

      expect(r.requests, hasLength(1));
      expect(r.requests.single.method, 'GET');
      expect(r.requests.single.url, Uri.parse('$_baseUrl/teams'));
      expect(r.requests.single.headers['authorization'], 'Bearer a');
      expect(teams.map((t) => t.id), ['t1', 't2']);
    });

    test('AC-1 reads the token on every call', () async {
      final storage = FakeTokenStorage(initial: _tokens);
      final r = _Recorder((_) async => _json([]));
      final api = r.api(storage: storage);

      await api.fetchTeams();
      await storage
          .write(const AuthTokens(accessToken: 'a2', refreshToken: 'r2'));
      await api.fetchTeams();

      expect(r.requests[0].headers['authorization'], 'Bearer a');
      expect(r.requests[1].headers['authorization'], 'Bearer a2');
    });

    test('AC-1 a 401 propagates as ApiException 401', () async {
      final r = _Recorder((_) async => _json({'detail': 'expired'}, 401));

      await expectLater(
        r.api().fetchTeams(),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)),
      );
    });

    test('AC-1 a 500 propagates as ApiException 500', () async {
      final r = _Recorder((_) async => http.Response('boom', 500));

      await expectLater(
        r.api().fetchTeams(),
        throwsA(isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 500)),
      );
    });

    test('AC-1 a malformed 200 propagates as FormatException', () async {
      final r = _Recorder((_) async => _json({'items': []}));

      await expectLater(r.api().fetchTeams(), throwsFormatException);
    });

    test('AC-1 a transport failure propagates as ClientException', () async {
      final r = _Recorder((_) async => throw http.ClientException('offline'));

      await expectLater(
          r.api().fetchTeams(), throwsA(isA<http.ClientException>()));
    });
  });

  group('TeamApi.join', () {
    test('AC-14 posts {"join_code": code} to base/teams/join with Bearer',
        () async {
      final r = _Recorder((_) async => _json(_t2Json, 201));

      await r.api().join('abc123');

      expect(r.requests, hasLength(1));
      final request = r.requests.single;
      expect(request.method, 'POST');
      expect(request.url, Uri.parse('$_baseUrl/teams/join'));
      expect(request.headers['authorization'], 'Bearer a');
      expect(request.headers['content-type'], startsWith('application/json'));
      expect(jsonDecode(request.body), {'join_code': 'abc123'});
    });

    test('AC-14 sends the code exactly as typed', () async {
      final r = _Recorder((_) async => _json(_t2Json, 201));

      await r.api().join(' AbC123 ');

      expect(jsonDecode(r.requests.single.body), {'join_code': ' AbC123 '});
    });

    test('AC-15 a 201 returns the joined TeamSummary', () async {
      final r = _Recorder((_) async => _json(_t2Json, 201));

      expect(await r.api().join('abc123'), _t2);
    });

    test('AC-16 a 409 throws JoinException(alreadyMember: true)', () async {
      final r = _Recorder(
          (_) async => _json({'detail': '이미 속한 팀입니다.'}, 409));

      await expectLater(
        r.api().join('abc123'),
        throwsA(isA<JoinException>()
            .having((e) => e.alreadyMember, 'alreadyMember', isTrue)
            .having((e) => e.message, 'message', '이미 속한 팀입니다.')),
      );
    });

    test('AC-16 a 409 uses alreadyMemberMessage whatever the body', () async {
      final r = _Recorder((_) async => http.Response('', 409));

      await expectLater(
        r.api().join('abc123'),
        throwsA(isA<JoinException>()
            .having((e) => e.alreadyMember, 'alreadyMember', isTrue)
            .having((e) => e.message, 'message', alreadyMemberMessage)),
      );
    });

    final failures = <String, (http.Response, String)>{
      '403 detail': (
        _json({'detail': '초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.'}, 403),
        '초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.',
      ),
      '429 detail': (
        _json({'detail': '요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.'}, 429),
        '요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.',
      ),
      '401 detail': (
        _json({'detail': '토큰이 만료되었습니다.'}, 401),
        '토큰이 만료되었습니다.',
      ),
      '422 list detail': (
        _json({
          'detail': [
            {'loc': ['body', 'join_code'], 'msg': 'too long', 'type': 'x'},
          ],
        }, 422),
        '이메일 또는 비밀번호를 확인해 주세요',
      ),
      '500 non-JSON': (http.Response('boom', 500), '서버에 연결할 수 없습니다'),
    };
    failures.forEach((name, failure) {
      final (response, message) = failure;
      test('AC-17 $name -> "$message"', () async {
        final r = _Recorder((_) async => response);

        await expectLater(
          r.api().join('abc123'),
          throwsA(isA<JoinException>()
              .having((e) => e.message, 'message', message)
              .having((e) => e.alreadyMember, 'alreadyMember', isFalse)
              // F-3 AC-7: only a settled 401 means the session is over.
              .having((e) => e.sessionEnded, 'sessionEnded',
                  name == '401 detail')),
        );
      });
    });

    test('AC-17 a ClientException -> 서버에 연결할 수 없습니다', () async {
      final r = _Recorder((_) async => throw http.ClientException('offline'));

      await expectLater(
        r.api().join('abc123'),
        throwsA(isA<JoinException>()
            .having((e) => e.message, 'message', '서버에 연결할 수 없습니다')
            .having((e) => e.alreadyMember, 'alreadyMember', isFalse)),
      );
    });

    test('AC-17 a timeout -> 서버에 연결할 수 없습니다', () async {
      final never = Completer<http.Response>();
      final r = _Recorder(
        (_) => never.future,
        timeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        r.api().join('abc123'),
        throwsA(isA<JoinException>()
            .having((e) => e.message, 'message', '서버에 연결할 수 없습니다')),
      );
    });

    test('AC-17 a malformed 201 body -> 서버에 연결할 수 없습니다', () async {
      final r = _Recorder((_) async => _json({'id': 't2'}, 201));

      await expectLater(
        r.api().join('abc123'),
        throwsA(isA<JoinException>()
            .having((e) => e.message, 'message', '서버에 연결할 수 없습니다')),
      );
    });
  });

  group('F-3 refresh and retry', () {
    /// Accepts only Bearer a2 on data paths; [refresh] answers auth/refresh.
    _Recorder expired({
      required http.Response Function() ok,
      Future<http.Response> Function()? refresh,
    }) =>
        _Recorder((request) async {
          if (request.url.path == '/api/auth/refresh') {
            return refresh == null
                ? _json({'access_token': 'a2', 'refresh_token': 'r2'})
                : await refresh();
          }
          return request.headers['authorization'] == 'Bearer a2'
              ? ok()
              : _json({'detail': '토큰이 만료되었습니다.'}, 401);
        });

    List<String> sent(_Recorder r) => [
          for (final q in r.requests)
            '${q.method} ${q.url.path} ${q.headers['authorization'] ?? '-'}',
        ];

    test('AC-3 fetchTeams refreshes and retries', () async {
      final r = expired(ok: () => _json([_t1Json, _t2Json]));

      final teams = await r.api().fetchTeams();

      expect(teams.map((t) => t.id), ['t1', 't2']);
      expect(sent(r), [
        'GET /api/teams Bearer a',
        'POST /api/auth/refresh -',
        'GET /api/teams Bearer a2',
      ]);
    });

    test('AC-3 join refreshes and resends the same code', () async {
      final r = expired(ok: () => _json(_t2Json, 201));

      expect(await r.api().join(' AbC123 '), _t2);
      expect(sent(r), [
        'POST /api/teams/join Bearer a',
        'POST /api/auth/refresh -',
        'POST /api/teams/join Bearer a2',
      ]);
      expect(jsonDecode(r.requests.first.body), {'join_code': ' AbC123 '});
      expect(jsonDecode(r.requests.last.body), {'join_code': ' AbC123 '});
    });

    test('AC-3 a 409 on the retried join is still alreadyMember', () async {
      final r = expired(ok: () => _json({'detail': '이미 속한 팀입니다.'}, 409));

      await expectLater(
        r.api().join('abc123'),
        throwsA(isA<JoinException>()
            .having((e) => e.alreadyMember, 'alreadyMember', isTrue)
            .having((e) => e.sessionEnded, 'sessionEnded', isFalse)),
      );
    });

    test('AC-7 join with a rejected refresh -> sessionEnded', () async {
      final r = expired(
        ok: () => _json(_t2Json, 201),
        refresh: () async => _json({'detail': 'rejected'}, 401),
      );

      await expectLater(
        r.api().join('abc123'),
        throwsA(isA<JoinException>()
            .having((e) => e.sessionEnded, 'sessionEnded', isTrue)
            .having((e) => e.alreadyMember, 'alreadyMember', isFalse)),
      );
      expect(sent(r), [
        'POST /api/teams/join Bearer a',
        'POST /api/auth/refresh -',
      ]);
    });

    final passing = <String, Future<http.Response> Function()>{
      '500': () async => http.Response('boom', 500),
      '429': () async => _json({'detail': '요청이 너무 많습니다.'}, 429),
      'ClientException': () async => throw http.ClientException('offline'),
    };
    passing.forEach((name, refresh) {
      test('AC-9 join with refresh $name -> 서버에 연결할 수 없습니다', () async {
        final r = expired(ok: () => _json(_t2Json, 201), refresh: refresh);

        await expectLater(
          r.api().join('abc123'),
          throwsA(isA<JoinException>()
              .having((e) => e.message, 'message', '서버에 연결할 수 없습니다')
              .having((e) => e.sessionEnded, 'sessionEnded', isFalse)
              .having((e) => e.alreadyMember, 'alreadyMember', isFalse)),
        );
      });

      test('AC-9 fetchTeams with refresh $name is not a 401', () async {
        final r = expired(ok: () => _json([]), refresh: refresh);

        await expectLater(
          r.api().fetchTeams(),
          throwsA(isA<SessionUnavailableException>()),
        );
      });
    });
  });
}
