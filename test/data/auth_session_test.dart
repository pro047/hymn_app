import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/auth_session.dart';
import 'package:hymn_app/data/scores_api.dart';
import 'package:hymn_app/data/team_api.dart';
import 'package:hymn_app/data/token_storage.dart';

import '../support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';
const _old = AuthTokens(accessToken: 'a', refreshToken: 'r');
const _next = AuthTokens(accessToken: 'a2', refreshToken: 'r2');
const _relogin = AuthTokens(accessToken: 'b', refreshToken: 'rb');

typedef _Handler = Future<http.Response> Function(http.Request request);

http.Response _json(Object payload, [int status = 200]) => http.Response(
      jsonEncode(payload),
      status,
      headers: {'content-type': 'application/json'},
    );

http.Response _pair(String access, String refresh) => _json({
      'access_token': access,
      'refresh_token': refresh,
      'token_type': 'bearer',
      'expires_in': 3600,
    });

http.Response _rejected() => _json({'detail': 'refresh rejected'}, 401);

/// Fake server plus the session under test.
///
/// Data paths answer 200 '[]' to a token in [accepted] and 401 to any other;
/// the 401 body names the token it refused.
class _Rig {
  _Rig({AuthTokens? stored = _old, Duration? timeout})
      : storage = FakeTokenStorage(initial: stored) {
    client = ApiClient(
      baseUrl: _baseUrl,
      timeout: timeout ?? ApiClient.defaultTimeout,
      httpClient: MockClient((request) async {
        requests.add(request);
        final path = _path(request);
        if (path == 'auth/refresh') return refresh(request);
        await held[path]?.future;
        final custom = data;
        if (custom != null) return custom(request);
        return byToken(request);
      }),
    );
    session = AuthSession(client: client, tokenStorage: storage);
  }

  final FakeTokenStorage storage;
  late final ApiClient client;
  late final AuthSession session;
  final List<http.Request> requests = [];

  Set<String> accepted = {'a2'};
  _Handler refresh = (_) async => _pair('a2', 'r2');

  /// Replaces the token check on data paths.
  _Handler? data;

  /// Data paths that wait before answering.
  final Map<String, Completer<void>> held = {};

  static String _path(http.Request r) =>
      r.url.path.substring('/api/'.length);

  static String? _token(http.Request r) =>
      r.headers['authorization']?.substring('Bearer '.length);

  http.Response byToken(http.Request request) {
    final token = _token(request);
    return accepted.contains(token)
        ? _json([])
        : _json({'detail': 'refused $token'}, 401);
  }

  List<String> get log => [
        for (final r in requests)
          '${r.method} ${_path(r)} ${r.headers['authorization'] ?? '-'}',
      ];

  /// Refresh tokens sent to auth/refresh, in order.
  List<Object?> get refreshes => [
        for (final r in requests)
          if (_path(r) == 'auth/refresh')
            (jsonDecode(r.body) as Map)['refresh_token'],
      ];

  List<String> get dataLog =>
      log.where((line) => !line.contains('auth/refresh')).toList();

  /// The response, or whatever was thrown. Listens right away so that a
  /// failure is never reported as unhandled.
  Future<Object> get(String path) => _outcome(session.get(path));
}

Future<Object> _outcome(Future<Object> future) =>
    future.then<Object>((value) => value, onError: (Object e) => e);

Matcher get _ok =>
    isA<http.Response>().having((r) => r.statusCode, 'statusCode', 200);

TypeMatcher<ApiException> _status(int code) =>
    isA<ApiException>().having((e) => e.statusCode, 'statusCode', code);

/// The ApiException(401) that answered a request sent with [token].
Matcher _refused(String? token) =>
    _status(401).having((e) => e.body, 'body',
        contains('refused $token'));

Matcher get _unavailable => isA<SessionUnavailableException>();

void main() {
  group('AC-1 refresh then retry', () {
    test('AC-1 sends list(a) -> refresh(r, no Bearer) -> list(a2)', () async {
      final g = _Rig();

      expect(await g.get('teams/t1/scores'), _ok);

      expect(g.log, [
        'GET teams/t1/scores Bearer a',
        'POST auth/refresh -',
        'GET teams/t1/scores Bearer a2',
      ]);
      expect(jsonDecode(g.requests[1].body), {'refresh_token': 'r'});
      expect(g.storage.current, _next);
    });

    test('AC-1 a 200 is returned as is, with no refresh', () async {
      final g = _Rig()..accepted = {'a'};

      expect(await g.get('teams'), _ok);

      expect(g.log, ['GET teams Bearer a']);
      expect(g.storage.current, _old);
    });

    test('AC-1 an empty storage sends no Authorization header', () async {
      final g = _Rig(stored: null)..data = (_) async => _json([]);

      expect(await g.get('teams'), _ok);

      expect(g.log, ['GET teams -']);
    });
  });

  group('AC-2 the new pair is stored', () {
    test('AC-2 the next refresh sends r2, not r', () async {
      final g = _Rig();
      expect(await g.get('x'), _ok);
      expect(g.storage.current, _next);

      g.accepted = {'a3'};
      g.refresh = (_) async => _pair('a3', 'r3');
      expect(await g.get('x'), _ok);

      expect(g.refreshes, ['r', 'r2']);
      expect(g.storage.current,
          const AuthTokens(accessToken: 'a3', refreshToken: 'r3'));
    });

    test('AC-2 a failed write ends the session without a retry', () async {
      final g = _Rig()..storage.failWrite = true;

      expect(await g.get('x'), _refused('a'));
      expect(g.log, ['GET x Bearer a', 'POST auth/refresh -']);
      expect(g.storage.current, isNull);

      expect(await g.get('y'), _status(401));
      expect(g.refreshes, ['r']);

      expect(await g.session.close(), _next);
      // The kept pair is handed over once.
      expect(await g.session.close(), isNull);
    });

    test('AC-2 a failed write ends every waiting request', () async {
      final g = _Rig()..storage.failWrite = true;

      final results = await Future.wait([g.get('1'), g.get('2'), g.get('3')]);

      expect(results, everyElement(_refused('a')));
      expect(g.refreshes, ['r']);
      expect(g.dataLog, unorderedEquals(
          ['GET 1 Bearer a', 'GET 2 Bearer a', 'GET 3 Bearer a']));
    });

    test('AC-2 a 401 landing after a failed write does not refresh', () async {
      final g = _Rig()..storage.failWrite = true;
      g.held['late'] = Completer<void>();
      final late_ = g.get('late');
      expect(await g.get('first'), _refused('a'));

      g.held['late']!.complete();

      expect(await late_, _refused('a'));
      expect(g.refreshes, ['r']);
    });

    // What the next request answers is left open on purpose; only the reuse
    // of a spent refresh token is ruled out.
    test('AC-2 write and clear both failing still refreshes once', () async {
      final g = _Rig()
        ..storage.failWrite = true
        ..storage.failClear = true;

      expect(await g.get('x'), _refused('a'));
      await g.get('y');

      expect(g.refreshes, ['r']);
      expect(await g.session.close(), _next);
    });

    test('AC-2 open() after a failed write allows refreshing again', () async {
      final g = _Rig()..storage.failWrite = true;
      expect(await g.get('x'), _refused('a'));
      await g.session.close();

      g.storage.failWrite = false;
      await g.storage.write(_relogin);
      g.session.open();

      expect(await g.get('y'), _ok);
      expect(g.refreshes, ['r', 'rb']);
      expect(g.storage.current, _next);
    });
  });

  group('AC-3 postJson', () {
    test('AC-3 the retry carries the same body', () async {
      final g = _Rig();
      g.data = (request) async => g.accepted.contains(_Rig._token(request))
          ? _json({'id': 't2'}, 201)
          : g.byToken(request);

      final result = await _outcome(
          g.session.postJson('teams/join', {'join_code': 'abc'}));

      expect(result,
          isA<http.Response>().having((r) => r.statusCode, 'status', 201));
      expect(g.log, [
        'POST teams/join Bearer a',
        'POST auth/refresh -',
        'POST teams/join Bearer a2',
      ]);
      expect(jsonDecode(g.requests.first.body), {'join_code': 'abc'});
      expect(jsonDecode(g.requests.last.body), {'join_code': 'abc'});
    });
  });

  group('AC-4 the retry fails', () {
    test('AC-4 a 401 on the retry is final', () async {
      final g = _Rig()..accepted = {};

      expect(await g.get('x'), _refused('a2'));

      expect(g.log,
          ['GET x Bearer a', 'POST auth/refresh -', 'GET x Bearer a2']);
    });

    test('AC-4 a 500 on the retry propagates as 500', () async {
      final g = _Rig();
      g.data = (request) async => _Rig._token(request) == 'a2'
          ? http.Response('boom', 500)
          : g.byToken(request);

      expect(await g.get('x'), _status(500));
      expect(g.refreshes, ['r']);
    });
  });

  group('AC-5 one refresh for many 401s', () {
    test('AC-5 three at once share one refresh', () async {
      final g = _Rig();

      final results = await Future.wait([g.get('1'), g.get('2'), g.get('3')]);

      expect(results, everyElement(_ok));
      expect(g.refreshes, ['r']);
      expect(
        g.dataLog,
        unorderedEquals([
          'GET 1 Bearer a',
          'GET 2 Bearer a',
          'GET 3 Bearer a',
          'GET 1 Bearer a2',
          'GET 2 Bearer a2',
          'GET 3 Bearer a2',
        ]),
      );
    });

    test('AC-5 a 401 landing after the refresh reuses its result', () async {
      final g = _Rig();
      g.held['late'] = Completer<void>();
      final late_ = g.get('late');
      expect(await g.get('first'), _ok);

      g.held['late']!.complete();

      expect(await late_, _ok);
      expect(g.refreshes, ['r']);
      expect(g.log.last, 'GET late Bearer a2');
    });

    test('AC-5 three at once share one rejection', () async {
      final g = _Rig()..refresh = (_) async => _rejected();

      final results = await Future.wait([g.get('1'), g.get('2'), g.get('3')]);

      expect(results, everyElement(_refused('a')));
      expect(g.refreshes, ['r']);
    });

    test('AC-5 ScoresApi and TeamApi share it through one session', () async {
      final g = _Rig();
      final scores = ScoresApi(session: g.session);
      final teams = TeamApi(session: g.session);

      final results = await Future.wait<List<Object>>([
        scores.fetchScores(teamId: 't1'),
        teams.fetchTeams(),
      ]);

      expect(results, [isEmpty, isEmpty]);
      expect(g.refreshes, ['r']);
      expect(g.dataLog, hasLength(4));
    });
  });

  group('AC-7 the session is over', () {
    test('AC-7 a rejected refresh returns the first 401', () async {
      final g = _Rig()..refresh = (_) async => _rejected();

      expect(await g.get('x'), _refused('a'));

      expect(g.log, ['GET x Bearer a', 'POST auth/refresh -']);
      expect(await g.session.close(), _old);
    });

    test('AC-7 an empty refresh token is rejected without a request', () async {
      final g = _Rig(
          stored: const AuthTokens(accessToken: 'a', refreshToken: ''));

      expect(await g.get('x'), _refused('a'));
      expect(g.log, ['GET x Bearer a']);
    });

    test('AC-7 no stored pair is rejected without a request', () async {
      final g = _Rig(stored: null);

      expect(await g.get('x'), _refused(null));
      expect(g.log, ['GET x -']);
    });

    test('AC-7 no storage at all is rejected without a request', () async {
      final g = _Rig();
      final session = AuthSession(client: g.client);

      expect(await _outcome(session.get('x')), _refused(null));
      expect(g.log, ['GET x -']);
    });
  });

  group('AC-8 a 401 for a pair that was already replaced', () {
    test('AC-8 storage moved to (a2, r2) meanwhile -> retry with a2', () async {
      final g = _Rig();
      g.refresh = (_) async {
        await g.storage.write(_next);
        return _rejected();
      };

      expect(await g.get('x'), _ok);

      expect(g.refreshes, ['r']);
      expect(g.log.last, 'GET x Bearer a2');
      expect(g.storage.current, _next);
    });

    test('AC-8 storage emptied meanwhile -> session over', () async {
      final g = _Rig();
      g.refresh = (_) async {
        await g.storage.clear();
        return _rejected();
      };

      expect(await g.get('x'), _refused('a'));
      expect(g.dataLog, ['GET x Bearer a']);
    });

    test('AC-8 an empty refresh token meanwhile -> session over', () async {
      final g = _Rig();
      g.refresh = (_) async {
        await g.storage
            .write(const AuthTokens(accessToken: 'a2', refreshToken: ''));
        return _rejected();
      };

      expect(await g.get('x'), _refused('a'));
      expect(g.dataLog, ['GET x Bearer a']);
    });

    test('AC-8 storage already new when the 401 lands -> no refresh', () async {
      final g = _Rig();
      g.held['x'] = Completer<void>();
      final pending = g.get('x');
      await pumpEventQueue();
      await g.storage.write(_next);

      g.held['x']!.complete();

      expect(await pending, _ok);
      expect(g.log, ['GET x Bearer a', 'GET x Bearer a2']);
    });
  });

  group('AC-9 a refresh that fails for a passing reason', () {
    final failures = <String, _Handler>{
      'ClientException': (_) async => throw http.ClientException('offline'),
      '500': (_) async => http.Response('boom', 500),
      '429': (_) async => _json({'detail': 'slow down'}, 429),
      '422': (_) async => _json({'detail': []}, 422),
      '200 without a pair': (_) async => _json({'ok': true}),
      '200 with a nested pair': (_) async => _json({
            'tokens': {'access_token': 'a2', 'refresh_token': 'r2'},
          }),
      '200 that is not JSON': (_) async => http.Response('<html>', 200),
    };
    failures.forEach((name, refresh) {
      test('AC-9 $name -> SessionUnavailableException, tokens kept', () async {
        final g = _Rig()..refresh = refresh;

        expect(await g.get('x'), _unavailable);

        expect(g.log, ['GET x Bearer a', 'POST auth/refresh -']);
        expect(g.storage.current, _old);
        expect(g.storage.clearCount, 0);
      });
    });

    test('AC-9 a timeout -> SessionUnavailableException', () async {
      final g = _Rig(timeout: const Duration(milliseconds: 10))
        ..refresh = (_) => Completer<http.Response>().future;

      expect(await g.get('x'), _unavailable);
      expect(g.storage.current, _old);
    });

    test('AC-9 a throwing read before the refresh', () async {
      final g = _Rig();
      g.data = (request) async {
        g.storage.failRead = true;
        return g.byToken(request);
      };

      expect(await g.get('x'), _unavailable);
      expect(g.refreshes, isEmpty);
      expect(g.storage.current, _old);
    });

    test('AC-9 a throwing read after a rejected refresh', () async {
      final g = _Rig();
      g.refresh = (_) async {
        g.storage.failRead = true;
        return _rejected();
      };

      expect(await g.get('x'), _unavailable);
      expect(g.storage.current, _old);
    });

    test('AC-10 the next request refreshes again and succeeds', () async {
      final g = _Rig()..refresh = (_) async => http.Response('boom', 500);
      expect(await g.get('x'), _unavailable);

      g.refresh = (_) async => _pair('a2', 'r2');

      expect(await g.get('x'), _ok);
      expect(g.refreshes, ['r', 'r']);
      expect(g.storage.current, _next);
    });
  });

  group('FR-5 other failures never refresh', () {
    for (final status in [403, 404, 409, 429, 500]) {
      test('FR-5 $status propagates unchanged', () async {
        final g = _Rig()..data = (_) async => http.Response('no', status);

        expect(await g.get('x'), _status(status));
        expect(g.log, ['GET x Bearer a']);
      });
    }

    test('FR-5 a ClientException propagates unchanged', () async {
      final g = _Rig()
        ..data = (_) async => throw http.ClientException('offline');

      expect(await g.get('x'), isA<http.ClientException>());
      expect(g.log, ['GET x Bearer a']);
    });
  });

  group('AC-11 logging out during a refresh', () {
    final answers = <String, http.Response Function()>{
      '200': () => _pair('a2', 'r2'),
      '401': _rejected,
    };
    answers.forEach((name, answer) {
      test('AC-11 a late $name stores nothing and is not a 401', () async {
        final hold = Completer<http.Response>();
        final g = _Rig()..refresh = (_) => hold.future;
        final pending = g.get('x');
        await pumpEventQueue();
        expect(g.refreshes, ['r']);

        expect(await g.session.close(), _old);
        await g.storage.clear();
        hold.complete(answer());

        expect(await pending, _unavailable);
        expect(g.storage.current, isNull);
        expect(g.storage.writeCount, 0);
        expect(g.dataLog, ['GET x Bearer a']);
      });
    });

    test('AC-11 close() takes effect before its first await', () async {
      final hold = Completer<http.Response>();
      final g = _Rig()..refresh = (_) => hold.future;
      final pending = g.get('x');
      await pumpEventQueue();

      final closing = g.session.close();
      hold.complete(_pair('a2', 'r2'));

      expect(await closing, _old);
      expect(await pending, _unavailable);
      expect(g.storage.writeCount, 0);
    });

    test('AC-11 close() waits for a running write and returns its pair',
        () async {
      final g = _Rig();
      final gate = g.storage.writeGate = Completer<void>();
      final pending = g.get('x');
      await pumpEventQueue();
      expect(g.storage.writeCount, 1);

      var closed = false;
      final closing = g.session.close().whenComplete(() => closed = true);
      await pumpEventQueue();
      expect(closed, isFalse);
      gate.complete();

      expect(await closing, _next);
      await g.storage.clear();
      expect(await pending, _unavailable);
      await pumpEventQueue();
      expect(g.storage.current, isNull);
      expect(g.dataLog, ['GET x Bearer a']);
    });

    test('AC-11 close() during a failing write returns the unsaved pair',
        () async {
      final g = _Rig()..storage.failWrite = true;
      final gate = g.storage.writeGate = Completer<void>();
      final pending = g.get('x');
      await pumpEventQueue();

      final closing = g.session.close();
      gate.complete();

      expect(await closing, _next);
      expect(await pending, _unavailable);
      expect(g.storage.current, isNull);
    });

    test('AC-11 closing during the retry hides its 401', () async {
      final hold = Completer<void>();
      final g = _Rig()..accepted = {};
      g.data = (request) async {
        if (_Rig._token(request) == 'a2') await hold.future;
        return g.byToken(request);
      };
      final pending = g.get('x');
      await pumpEventQueue();
      expect(g.log.last, 'GET x Bearer a2');

      expect(await g.session.close(), _next);
      hold.complete();

      expect(await pending, _unavailable);
      expect(g.refreshes, ['r']);
    });

    test('AC-11 a 401 while closed does not refresh', () async {
      final g = _Rig();
      await g.session.close();

      expect(await g.get('x'), _unavailable);
      expect(g.log, ['GET x Bearer a']);
    });

    test('AC-11 close() returns null when nothing can be read', () async {
      expect(await _Rig(stored: null).session.close(), isNull);

      final g = _Rig()..storage.failRead = true;
      expect(await g.session.close(), isNull);
    });
  });

  group('AC-12 logging in again', () {
    final answers = <String, http.Response Function()>{
      '200': () => _pair('a2', 'r2'),
      '401': _rejected,
    };
    answers.forEach((name, answer) {
      test('AC-12 an old refresh $name leaves the new pair alone', () async {
        final hold = Completer<http.Response>();
        final g = _Rig()..refresh = (_) => hold.future;
        final pending = g.get('x');
        await pumpEventQueue();
        await g.session.close();
        await g.storage.clear();
        await g.storage.write(_relogin);
        g.session.open();

        hold.complete(answer());

        expect(await pending, _unavailable);
        expect(g.storage.current, _relogin);
        expect(g.dataLog, ['GET x Bearer a']);

        g.accepted = {'b'};
        expect(await g.get('y'), _ok);
      });
    });

    test('AC-12 the new session runs and shares its own refresh', () async {
      final oldHold = Completer<http.Response>();
      final newHold = Completer<http.Response>();
      final g = _Rig()..accepted = {'b2'};
      g.refresh = (request) =>
          request.body.contains('"rb"') ? newHold.future : oldHold.future;
      final before = g.get('before');
      await pumpEventQueue();
      await g.session.close();
      await g.storage.write(_relogin);
      g.session.open();

      final first = g.get('first');
      await pumpEventQueue();
      expect(g.refreshes, ['r', 'rb']);

      // The old refresh ending must not drop the new one that is running.
      oldHold.complete(_pair('a2', 'r2'));
      expect(await before, _unavailable);
      expect(g.storage.current, _relogin);
      final second = g.get('second');
      await pumpEventQueue();
      expect(g.refreshes, ['r', 'rb']);

      newHold.complete(_pair('b2', 'rb2'));
      expect(await first, _ok);
      expect(await second, _ok);
      expect(g.storage.current,
          const AuthTokens(accessToken: 'b2', refreshToken: 'rb2'));
    });

    test('AC-12 a request from the closed gap is not resent as the new user',
        () async {
      final g = _Rig()..accepted = {'b'};
      await g.session.close();
      g.held['teams/join'] = Completer<void>();
      final pending = _outcome(
          g.session.postJson('teams/join', {'join_code': 'abc'}));
      await pumpEventQueue();
      await g.storage.write(_relogin);
      g.session.open();

      g.held['teams/join']!.complete();

      expect(await pending, _unavailable);
      expect(g.log, ['POST teams/join Bearer a']);
      expect(g.storage.current, _relogin);
    });
  });
}
