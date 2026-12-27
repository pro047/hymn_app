import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';

const _baseUrl = 'http://api.test/api';

void main() {
  test('joins the base url and path without an Authorization header',
      () async {
    late http.Request captured;
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response('[]', 200);
      }),
    );

    final response = await client.get('scores');

    expect(response.statusCode, 200);
    expect(captured.method, 'GET');
    expect(captured.url, Uri.parse('$_baseUrl/scores'));
    expect(captured.headers.containsKey('authorization'), isFalse);
  });

  test('throws ApiException carrying the status code on a short body',
      () async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient(
        (_) async => http.Response('{"detail":"x"}', 401),
      ),
    );

    expect(
      client.get('scores'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having(
              (e) => e.toString(),
              'message',
              'Exception: Failed to load scores (401) / $_baseUrl',
            ),
      ),
    );
  });

  test('throws ApiException on a body longer than the logged head',
      () async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient((_) async => http.Response('x' * 200, 500)),
    );

    expect(
      client.get('scores'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 500)),
    );
  });

  // AC-7: the list request carries the access token only when one is given.
  test('AC-7 get adds a Bearer header when bearerToken is given', () async {
    late http.Request captured;
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response('[]', 200);
      }),
    );

    await client.get('scores', bearerToken: 't');

    expect(captured.url, Uri.parse('$_baseUrl/scores'));
    expect(captured.headers['authorization'], 'Bearer t');
  });

  test('AC-7 get with a null bearerToken sends no Authorization header',
      () async {
    late http.Request captured;
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response('[]', 200);
      }),
    );

    await client.get('scores', bearerToken: null);

    expect(captured.headers.containsKey('authorization'), isFalse);
  });

  test('AC-4 get keeps the error body on ApiException', () async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient(
        (_) async => http.Response('{"detail":"x"}', 401),
      ),
    );

    await expectLater(
      client.get('scores'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.body, 'body', '{"detail":"x"}'),
      ),
    );
  });

  test('A6 get gives up after the client timeout', () async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      timeout: const Duration(milliseconds: 20),
      httpClient: MockClient((_) => Completer<http.Response>().future),
    );

    await expectLater(
      client.get('scores').timeout(const Duration(seconds: 1),
          onTimeout: () => fail('get never gave up')),
      throwsA(isA<TimeoutException>()),
    );
    expect(ApiClient.defaultTimeout, const Duration(seconds: 15));
  });

  test('ApiException body defaults to an empty string', () {
    final e = ApiException(500, 'scores', _baseUrl);
    expect(e.body, '');
    expect(e.toString(), 'Exception: Failed to load scores (500) / $_baseUrl');
  });

  group('postJson', () {
    test('AC-2 posts JSON to base/path', () async {
      late http.Request captured;
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('{}', 200);
        }),
      );

      final response = await client.postJson(
        'auth/login',
        {'email': 'm@t.com', 'password': 'pw'},
      );

      expect(response.statusCode, 200);
      expect(captured.method, 'POST');
      expect(captured.url, Uri.parse('$_baseUrl/auth/login'));
      expect(captured.headers['content-type'], startsWith('application/json'));
      expect(
        jsonDecode(captured.body),
        {'email': 'm@t.com', 'password': 'pw'},
      );
      expect(captured.headers.containsKey('authorization'), isFalse);
    });

    test('AC-15 treats 204 as success (logout answers 204)', () async {
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((_) async => http.Response('', 204)),
      );

      final response =
          await client.postJson('auth/logout', {'refresh_token': 'r'});

      expect(response.statusCode, 204);
    });

    test('treats 201 as success (any 2xx)', () async {
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((_) async => http.Response('{}', 201)),
      );

      final response = await client.postJson('auth/login', {});

      expect(response.statusCode, 201);
    });

    test('AC-5 a non-2xx throws ApiException with the UTF-8 body', () async {
      // No content-type header: the body must still be read as UTF-8.
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient(
          (_) async => http.Response.bytes(
            utf8.encode('{"detail":"한글 오류"}'),
            400,
          ),
        ),
      );

      await expectLater(
        client.postJson('auth/login', {}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.path, 'path', 'auth/login')
              .having((e) => e.body, 'body', '{"detail":"한글 오류"}'),
        ),
      );
    });

    test('a 500 throws ApiException with status 500', () async {
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((_) async => http.Response('boom', 500)),
      );

      await expectLater(
        client.postJson('auth/login', {}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 500)
              .having((e) => e.body, 'body', 'boom'),
        ),
      );
    });

    test('AC-5 a transport failure propagates as ClientException', () async {
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient(
          (_) async => throw http.ClientException('connection refused'),
        ),
      );

      await expectLater(
        client.postJson('auth/login', {}),
        throwsA(isA<http.ClientException>()),
      );
    });

    test('AC-5 the client timeout raises TimeoutException', () async {
      final never = Completer<http.Response>();
      final client = ApiClient(
        baseUrl: _baseUrl,
        timeout: const Duration(milliseconds: 10),
        httpClient: MockClient((_) => never.future),
      );

      await expectLater(
        client.postJson('auth/login', {}),
        throwsA(isA<TimeoutException>()),
      );
    });

    // AC-14: the join request carries the access token.
    test('AC-14 adds a Bearer header when bearerToken is given', () async {
      late http.Request captured;
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('{}', 201);
        }),
      );

      await client.postJson(
        'teams/join',
        {'join_code': 'abc123'},
        bearerToken: 't',
      );

      expect(captured.url, Uri.parse('$_baseUrl/teams/join'));
      expect(captured.headers['authorization'], 'Bearer t');
      expect(captured.headers['content-type'], startsWith('application/json'));
      expect(jsonDecode(captured.body), {'join_code': 'abc123'});
    });

    test('AC-14 a null bearerToken sends no Authorization header', () async {
      late http.Request captured;
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('{}', 200);
        }),
      );

      await client.postJson('auth/login', {}, bearerToken: null);

      expect(captured.headers.containsKey('authorization'), isFalse);
      expect(captured.headers['content-type'], startsWith('application/json'));
    });

    test('a per-call timeout overrides the client timeout', () async {
      final never = Completer<http.Response>();
      final client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((_) => never.future),
      );

      await expectLater(
        client.postJson(
          'auth/logout',
          {},
          timeout: const Duration(milliseconds: 10),
        ),
        throwsA(isA<TimeoutException>()),
      );
    });
  });
}
