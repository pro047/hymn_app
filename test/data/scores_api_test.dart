import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/auth_session.dart';
import 'package:hymn_app/data/scores_api.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/score_item.dart';

import '../support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';

Future<List<ScoreItem>> _fetchWith(MockClientHandler handler) {
  return http.runWithClient(
    () => ScoresApi().fetchScores(teamId: 't1'),
    () => MockClient(handler),
  );
}

http.Response _json(Object payload) {
  return http.Response(jsonEncode(payload), 200);
}

void main() {
  // ScoresApi reads the endpoint into a static final on first use,
  // so the env must be loaded once before any test touches it.
  setUpAll(() {
    dotenv.loadFromString(envString: 'SCORES_API_URL=$_baseUrl');
  });

  // AC-5: the list is fetched on the team path, never on plain /scores.
  test('AC-5 requests SCORES_API_URL/teams/<id>/scores without Authorization',
      () async {
    late http.Request captured;

    await _fetchWith((request) async {
      captured = request;
      return _json([]);
    });

    expect(captured.method, 'GET');
    expect(captured.url, Uri.parse('$_baseUrl/teams/t1/scores'));
    expect(captured.headers.containsKey('authorization'), isFalse);
  });

  test('AC-5 encodes the team id as a single path segment', () async {
    late http.Request captured;

    await http.runWithClient(
      () => ScoresApi().fetchScores(teamId: 'a/b c'),
      () => MockClient((request) async {
        captured = request;
        return _json([]);
      }),
    );

    expect(captured.url.pathSegments, ['api', 'teams', 'a/b c', 'scores']);
    expect(captured.url.path, '/api/teams/a%2Fb%20c/scores');
  });

  test('parses a top-level list payload', () async {
    final scores = await _fetchWith((_) async {
      return _json([
        {'id': 's1', 'title': 'First', 'week_of': '2026-09-13'},
        {'id': 's2', 'title': 'Second'},
      ]);
    });

    expect(scores.map((s) => s.id), ['s1', 's2']);
    expect(scores.first.title, 'First');
    expect(scores.first.date, DateTime(2026, 9, 13));
    expect(scores.last.date, isNull);
  });

  test('parses a payload wrapped in a data key', () async {
    final scores = await _fetchWith((_) async {
      return _json({
        'data': [
          {'id': 's1', 'title': 'First'},
        ],
      });
    });

    expect(scores.map((s) => s.id), ['s1']);
  });

  test('returns an empty list for an unknown payload shape', () async {
    final scores = await _fetchWith((_) async {
      return _json({'items': []});
    });

    expect(scores, isEmpty);
  });

  test('throws when the status is not 200', () async {
    // The error path logs the first 153 characters of the body,
    // so the body here is kept longer than that.
    final body = 'x' * 200;

    expect(
      _fetchWith((_) async => http.Response(body, 500)),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('(500)'),
        ),
      ),
    );
  });

  test('throws a status error when the error body is short', () async {
    // A 401 from the server is a short JSON body; the error path must
    // still reach the status check instead of failing while logging.
    expect(
      _fetchWith((_) async => http.Response('{"detail":"x"}', 401)),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('(401)'),
        ),
      ),
    );
  });

  group('AC-7 with an injected TokenStorage', () {
    late List<http.Request> requests;
    late ApiClient client;

    setUp(() {
      requests = [];
      client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          requests.add(request);
          return _json([]);
        }),
      );
    });

    test('AC-7 sends Authorization: Bearer <access token>', () async {
      final storage = FakeTokenStorage(
        initial: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      );

      await ScoresApi(client: client, tokenStorage: storage)
          .fetchScores(teamId: 't1');

      expect(requests, hasLength(1));
      expect(requests.single.url, Uri.parse('$_baseUrl/teams/t1/scores'));
      expect(requests.single.headers['authorization'], 'Bearer a');
    });

    test('AC-7 an empty storage sends no Authorization header', () async {
      await ScoresApi(client: client, tokenStorage: FakeTokenStorage())
          .fetchScores(teamId: 't1');

      expect(requests.single.headers.containsKey('authorization'), isFalse);
    });

    test('AC-7 no storage sends no Authorization header', () async {
      await ScoresApi(client: client).fetchScores(teamId: 't1');

      expect(requests.single.headers.containsKey('authorization'), isFalse);
    });

    test('AC-7 reads the storage on every call', () async {
      final storage = FakeTokenStorage();
      final api = ScoresApi(client: client, tokenStorage: storage);

      await api.fetchScores(teamId: 't1');
      await storage
          .write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
      await api.fetchScores(teamId: 't1');
      await storage
          .write(const AuthTokens(accessToken: 'a2', refreshToken: 'r2'));
      await api.fetchScores(teamId: 't1');

      expect(requests[0].headers.containsKey('authorization'), isFalse);
      expect(requests[1].headers['authorization'], 'Bearer a1');
      expect(requests[2].headers['authorization'], 'Bearer a2');
    });
  });

  test('AC-8 a 401 propagates as ApiException with status 401', () async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient(
        (_) async => http.Response('{"detail":"expired"}', 401),
      ),
    );
    final storage = FakeTokenStorage(
      initial: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    await expectLater(
      ScoresApi(client: client, tokenStorage: storage)
          .fetchScores(teamId: 't1'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
    );
  });

  group('F-3 AC-1 AC-3 fetchScores after the access token expired', () {
    late List<http.Request> requests;
    late ApiClient client;
    late FakeTokenStorage storage;

    setUp(() {
      requests = [];
      storage = FakeTokenStorage(
        initial: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      );
      client = ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/api/auth/refresh') {
            return _json({'access_token': 'a2', 'refresh_token': 'r2'});
          }
          return request.headers['authorization'] == 'Bearer a2'
              ? _json([
                  {'id': 's1', 'title': 'First'},
                ])
              : http.Response('{"detail":"expired"}', 401);
        }),
      );
    });

    void expectRefreshedOnce() {
      expect(requests.map((r) => r.url.path), [
        '/api/teams/t1/scores',
        '/api/auth/refresh',
        '/api/teams/t1/scores',
      ]);
      expect(requests[0].headers['authorization'], 'Bearer a');
      expect(requests[2].headers['authorization'], 'Bearer a2');
    }

    test('refreshes, retries with the new token and returns the list',
        () async {
      final scores = await ScoresApi(client: client, tokenStorage: storage)
          .fetchScores(teamId: 't1');

      expect(scores.map((s) => s.id), ['s1']);
      expectRefreshedOnce();
      expect(storage.current,
          const AuthTokens(accessToken: 'a2', refreshToken: 'r2'));
    });

    test('works the same through a given session', () async {
      final session = AuthSession(client: client, tokenStorage: storage);

      final scores =
          await ScoresApi(session: session).fetchScores(teamId: 't1');

      expect(scores.map((s) => s.id), ['s1']);
      expectRefreshedOnce();
    });
  });
}
