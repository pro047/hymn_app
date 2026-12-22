import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/auth_api.dart';
import 'package:hymn_app/data/token_storage.dart';

const _baseUrl = 'http://api.test/api';

const _loginOk =
    '{"tokens":{"access_token":"a","refresh_token":"r","expires_in":900},'
    '"user":{"id":"u1","email":"m@t.com"}}';

// Server wording (backend routes/auth.py:119,121, login_guard.py:45).
const _invalidCredentials = '이메일 또는 비밀번호가 올바르지 않습니다.';
const _churchMissing = '계정에 연결된 교회를 찾을 수 없습니다. 관리자에게 문의해 주세요.';
const _accountLocked = '로그인 시도가 너무 많습니다. 잠시 후 다시 시도해 주세요.';
const _rateLimited = '요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.';

http.Response _jsonBytes(Object payload, int status) => http.Response.bytes(
      utf8.encode(jsonEncode(payload)),
      status,
      headers: {'content-type': 'application/json'},
    );

AuthApi _authApi(MockClientHandler handler, {Duration? timeout}) {
  final client = timeout == null
      ? ApiClient(baseUrl: _baseUrl, httpClient: MockClient(handler))
      : ApiClient(
          baseUrl: _baseUrl,
          httpClient: MockClient(handler),
          timeout: timeout,
        );
  return AuthApi(client: client);
}

Matcher _loginFailure(String message) =>
    throwsA(isA<LoginException>().having((e) => e.message, 'message', message));

void main() {
  group('message constants (decided D:346, D:347, D:404)', () {
    test('wording is fixed', () {
      expect(networkErrorMessage, '서버에 연결할 수 없습니다');
      expect(loginFallbackMessage, '이메일 또는 비밀번호를 확인해 주세요');
      expect(emailEmptyMessage, '이메일을 입력해 주세요');
      expect(emailFormatMessage, '이메일 형식을 확인해 주세요');
      expect(passwordEmptyMessage, '비밀번호를 입력해 주세요');
    });
  });

  // AC-2: app-side input check (probe/email_rule.out, 15 cases).
  group('AC-2 validateLoginInput', () {
    final cases = <(String, String, String?)>[
      ('', 'pw', emailEmptyMessage),
      ('   ', 'pw', emailEmptyMessage),
      ('manual@test.com', '', passwordEmptyMessage),
      ('manual@test.com', 'pw', null),
      ('  Manual@Test.com  ', 'pw', null),
      ('manual', 'pw', emailFormatMessage),
      ('manual@', 'pw', emailFormatMessage),
      ('manual@test', 'pw', emailFormatMessage),
      ('@test.com', 'pw', emailFormatMessage),
      ('man ual@test.com', 'pw', emailFormatMessage),
      ('a@b@c.com', 'pw', emailFormatMessage),
      ('first.last+tag@sub.example.co.kr', 'pw', null),
      ('한글@test.com', 'pw', null),
      ('', '', emailEmptyMessage),
      ('manual@test.com', '   ', null),
    ];

    for (final (email, password, expected) in cases) {
      test('email="$email" password="$password" -> $expected', () {
        expect(validateLoginInput(email, password), expected);
      });
    }

    test('a short password is not checked by the app (D:405)', () {
      expect(validateLoginInput('manual@test.com', '1234567'), isNull);
    });
  });

  // AC-4: message for a non-2xx login response.
  group('AC-4 loginErrorMessage', () {
    test('string detail is shown as-is for 401/404/429', () {
      expect(
        loginErrorMessage(401, jsonEncode({'detail': _invalidCredentials})),
        _invalidCredentials,
      );
      expect(
        loginErrorMessage(404, jsonEncode({'detail': _churchMissing})),
        _churchMissing,
      );
      expect(
        loginErrorMessage(429, jsonEncode({'detail': _accountLocked})),
        _accountLocked,
      );
    });

    test('422 with a detail list -> fallback (D:346)', () {
      final body = jsonEncode({
        'detail': [
          {
            'type': 'value_error',
            'loc': ['body', 'email'],
            'msg': 'value is not a valid email address',
          },
        ],
      });
      expect(loginErrorMessage(422, body), loginFallbackMessage);
    });

    test('500 with a non-JSON body -> network message (D:347)', () {
      expect(
        loginErrorMessage(500, '<html>Internal Server Error</html>'),
        networkErrorMessage,
      );
    });

    test('502 with an empty body -> network message (D:347)', () {
      expect(loginErrorMessage(502, ''), networkErrorMessage);
    });

    test('500 with a string detail -> that string', () {
      expect(
        loginErrorMessage(500, jsonEncode({'detail': '점검 중입니다'})),
        '점검 중입니다',
      );
    });

    test('400 with a non-JSON body -> fallback', () {
      expect(loginErrorMessage(400, 'bad request'), loginFallbackMessage);
    });

    test('401 with a JSON list body -> fallback', () {
      expect(loginErrorMessage(401, '["x"]'), loginFallbackMessage);
    });

    test('401 with a null detail -> fallback', () {
      expect(loginErrorMessage(401, '{"detail":null}'), loginFallbackMessage);
    });

    test('503 with a detail object (not a string) -> network message', () {
      expect(
        loginErrorMessage(503, '{"detail":{"code":"down"}}'),
        networkErrorMessage,
      );
    });
  });

  group('AC-2 parseLoginTokens', () {
    test('reads tokens.access_token and tokens.refresh_token', () {
      expect(
        parseLoginTokens(_loginOk),
        const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      );
    });

    final bad = <String, String>{
      'no tokens key': '{"user":{}}',
      'missing access_token': '{"tokens":{"refresh_token":"r"}}',
      'missing refresh_token': '{"tokens":{"access_token":"a"}}',
      'non-string access_token':
          '{"tokens":{"access_token":1,"refresh_token":"r"}}',
      'non-string refresh_token':
          '{"tokens":{"access_token":"a","refresh_token":null}}',
      'empty access_token': '{"tokens":{"access_token":"","refresh_token":"r"}}',
      'empty refresh_token':
          '{"tokens":{"access_token":"a","refresh_token":""}}',
      'tokens is a list': '{"tokens":["a","r"]}',
      'body is a list': '[]',
      'body is not JSON': 'not json',
    };
    bad.forEach((name, body) {
      test('$name -> FormatException', () {
        expect(() => parseLoginTokens(body), throwsA(isA<FormatException>()));
      });
    });
  });

  // F-3 AC-1: the refresh response carries the pair at the top level.
  group('F-3 AC-1 parseRefreshTokens', () {
    test('reads access_token and refresh_token at the top level', () {
      expect(
        parseRefreshTokens(
          '{"access_token":"a2","refresh_token":"r2",'
          '"token_type":"bearer","expires_in":3600}',
        ),
        const AuthTokens(accessToken: 'a2', refreshToken: 'r2'),
      );
    });

    final bad = <String, String>{
      'missing access_token': '{"refresh_token":"r2"}',
      'missing refresh_token': '{"access_token":"a2"}',
      'empty access_token': '{"access_token":"","refresh_token":"r2"}',
      'empty refresh_token': '{"access_token":"a2","refresh_token":""}',
      'non-string access_token': '{"access_token":1,"refresh_token":"r2"}',
      'null refresh_token': '{"access_token":"a2","refresh_token":null}',
      'pair nested in tokens':
          '{"tokens":{"access_token":"a2","refresh_token":"r2"}}',
      'body is a list': '["a2","r2"]',
      'body is not JSON': '<html>',
      'empty body': '',
    };
    bad.forEach((name, body) {
      test('$name -> FormatException', () {
        expect(() => parseRefreshTokens(body), throwsA(isA<FormatException>()));
      });
    });
  });

  // F-3 FR-4: a 401 on login or logout never starts a refresh.
  group('F-3 FR-4 no refresh for login and logout', () {
    late List<String> paths;
    late AuthApi api;

    setUp(() {
      paths = [];
      api = _authApi((request) async {
        paths.add(request.url.path);
        return _jsonBytes({'detail': _invalidCredentials}, 401);
      });
    });

    test('login 401 sends auth/login only', () async {
      await expectLater(
        api.login(email: 'm@t.com', password: 'pw'),
        _loginFailure(_invalidCredentials),
      );
      expect(paths, ['/api/auth/login']);
    });

    test('logout 401 sends auth/logout only', () async {
      expect(await api.logout(refreshToken: 'r'), isFalse);
      expect(paths, ['/api/auth/logout']);
    });
  });

  group('AC-2 AuthApi.login success', () {
    test('POSTs trimmed email and raw password, returns tokens', () async {
      late http.Request captured;
      final api = _authApi((request) async {
        captured = request;
        return _jsonBytes(jsonDecode(_loginOk) as Object, 200);
      });

      final tokens = await api.login(email: '  m@t.com ', password: ' pw ');

      expect(tokens, const AuthTokens(accessToken: 'a', refreshToken: 'r'));
      expect(captured.method, 'POST');
      expect(captured.url, Uri.parse('$_baseUrl/auth/login'));
      expect(captured.headers['content-type'], startsWith('application/json'));
      expect(jsonDecode(captured.body), {'email': 'm@t.com', 'password': ' pw '});
      expect(captured.headers.containsKey('authorization'), isFalse);
    });

    test('email case is left to the server', () async {
      late http.Request captured;
      final api = _authApi((request) async {
        captured = request;
        return _jsonBytes(jsonDecode(_loginOk) as Object, 200);
      });

      await api.login(email: 'Manual@Test.com', password: 'pw');

      expect((jsonDecode(captured.body) as Map)['email'], 'Manual@Test.com');
    });

    test('2xx with an unparsable body -> LoginException(fallback)', () async {
      final api = _authApi((_) async => http.Response('{"ok":true}', 200));

      await expectLater(
        api.login(email: 'm@t.com', password: 'pw'),
        _loginFailure(loginFallbackMessage),
      );
    });
  });

  group('AC-4 AuthApi.login server failures', () {
    final serverMessages = <int, String>{
      401: _invalidCredentials,
      404: _churchMissing,
      429: _accountLocked,
    };
    serverMessages.forEach((status, message) {
      test('$status detail -> LoginException with the server wording',
          () async {
        final api = _authApi((_) async => _jsonBytes({'detail': message}, status));

        await expectLater(
          api.login(email: 'm@t.com', password: 'pw'),
          _loginFailure(message),
        );
      });
    });

    test('429 rate-limit detail -> that string', () async {
      final api =
          _authApi((_) async => _jsonBytes({'detail': _rateLimited}, 429));

      await expectLater(
        api.login(email: 'm@t.com', password: 'pw'),
        _loginFailure(_rateLimited),
      );
    });

    test('Korean detail without content-type is not garbled', () async {
      final api = _authApi(
        (_) async => http.Response.bytes(
          utf8.encode(jsonEncode({'detail': _invalidCredentials})),
          401,
        ),
      );

      await expectLater(
        api.login(email: 'm@t.com', password: 'pw'),
        _loginFailure(_invalidCredentials),
      );
    });

    test('422 detail list -> fallback', () async {
      final api = _authApi(
        (_) async => _jsonBytes({
          'detail': [
            {
              'type': 'string_too_short',
              'loc': ['body', 'password'],
              'msg': 'String should have at least 8 characters',
            },
          ],
        }, 422),
      );

      await expectLater(
        api.login(email: 'm@t.com', password: 'short'),
        _loginFailure(loginFallbackMessage),
      );
    });

    test('502 empty body -> network message', () async {
      final api = _authApi((_) async => http.Response('', 502));

      await expectLater(
        api.login(email: 'm@t.com', password: 'pw'),
        _loginFailure(networkErrorMessage),
      );
    });
  });

  group('AC-5 AuthApi.login network failures', () {
    test('ClientException -> network message', () async {
      final api = _authApi(
        (_) async => throw http.ClientException('connection refused'),
      );

      await expectLater(
        api.login(email: 'm@t.com', password: 'pw'),
        _loginFailure(networkErrorMessage),
      );
    });

    test('timeout -> network message', () async {
      final never = Completer<http.Response>();
      final api = _authApi(
        (_) => never.future,
        timeout: const Duration(milliseconds: 10),
      );

      await expectLater(
        api.login(email: 'm@t.com', password: 'pw'),
        _loginFailure(networkErrorMessage),
      );
    });
  });

  group('AC-15 AuthApi.logout', () {
    test('204 -> true; POSTs refresh_token without Authorization', () async {
      late http.Request captured;
      final api = _authApi((request) async {
        captured = request;
        return http.Response('', 204);
      });

      expect(await api.logout(refreshToken: 'r'), isTrue);
      expect(captured.method, 'POST');
      expect(captured.url, Uri.parse('$_baseUrl/auth/logout'));
      expect(captured.headers['content-type'], startsWith('application/json'));
      expect(jsonDecode(captured.body), {'refresh_token': 'r'});
      expect(captured.headers.containsKey('authorization'), isFalse);
    });

    final failures = <String, MockClientHandler>{
      '500': (_) async => http.Response('boom', 500),
      '429': (_) async => _jsonBytes({'detail': _rateLimited}, 429),
      'ClientException': (_) async => throw http.ClientException('offline'),
    };
    failures.forEach((name, handler) {
      test('$name -> false without throwing', () async {
        expect(await _authApi(handler).logout(refreshToken: 'r'), isFalse);
      });
    });

    testWidgets('no answer -> false once logoutTimeout passes',
        (tester) async {
      final never = Completer<http.Response>();
      // Default client timeout is longer than logoutTimeout; logout must
      // apply its own limit.
      final api = _authApi((_) => never.future);

      bool? result;
      Object? error;
      api.logout(refreshToken: 'r').then(
            (value) => result = value,
            onError: (Object e) => error = e,
          );

      await tester.pump(logoutTimeout - const Duration(milliseconds: 100));
      expect(result, isNull, reason: 'must still be waiting before the limit');

      await tester.pump(const Duration(milliseconds: 200));
      expect(error, isNull);
      expect(result, isFalse);
    });
  });
}
