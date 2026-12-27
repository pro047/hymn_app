import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/app.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/auth_api.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/team_summary.dart';
import 'package:hymn_app/screens/auth_gate.dart';
import 'package:hymn_app/screens/login_screen.dart';
import 'package:hymn_app/screens/root_screen.dart';

import '../support/fake_team_storage.dart';
import '../support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';
const _tokens = AuthTokens(accessToken: 'a', refreshToken: 'r');
const _t1 = TeamSummary(
  id: 't1',
  name: '찬양팀',
  churchId: 'c1',
  churchName: '은혜교회',
  role: 'member',
);

typedef _Handler = Future<http.Response> Function(http.Request request);

http.Response _json(Object payload, [int status = 200]) => http.Response(
      jsonEncode(payload),
      status,
      headers: {'content-type': 'application/json'},
    );

http.Response _loginOk() => _json({
      'tokens': {'access_token': 'a', 'refresh_token': 'r', 'expires_in': 900},
      'user': {'id': 'u1', 'email': 'manual@test.com'},
    });

http.Response _expired() => _json({'detail': 'token expired'}, 401);

http.Response _refreshed() => _json({
      'access_token': 'a2',
      'refresh_token': 'r2',
      'token_type': 'bearer',
      'expires_in': 3600,
    });

/// 200 with [payload] for Bearer a2 only; every other token is expired.
_Handler _onlyA2(Object payload) => (request) async =>
    request.headers['authorization'] == 'Bearer a2'
        ? _json(payload)
        : _expired();

/// Fake server: routes by path and records every request.
/// POST /auth/refresh is rejected (401) unless [refresh] says otherwise.
/// GET /teams answers [t1] by default; [scores] serves /teams/t1/scores.
class _Server {
  _Server({
    _Handler? scores,
    _Handler? teams,
    _Handler? login,
    _Handler? logout,
    _Handler? refresh,
  })  : refresh = refresh ?? ((_) async => _expired()),
        scores = scores ?? ((_) async => _json([])),
        teams = teams ?? ((_) async => _json([_t1.toJson()])),
        login = login ?? ((_) async => _loginOk()),
        logout = logout ?? ((_) async => http.Response('', 204));

  final _Handler scores;
  final _Handler teams;
  final _Handler login;
  final _Handler logout;
  final _Handler refresh;
  final List<http.Request> requests = [];

  List<http.Request> to(String path) =>
      requests.where((r) => r.url.path == '/api/$path').toList();

  ApiClient client() => ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) {
          requests.add(request);
          switch (request.url.path) {
            case '/api/teams/t1/scores':
              return scores(request);
            case '/api/teams':
              return teams(request);
            case '/api/auth/login':
              return login(request);
            case '/api/auth/logout':
              return logout(request);
            case '/api/auth/refresh':
              return refresh(request);
          }
          return Future.value(http.Response('not found', 404));
        }),
      );
}

Future<void> _noPrefetch(Iterable<String> urls) async {}

Future<void> _pumpApp(
  WidgetTester tester,
  FakeTokenStorage storage,
  _Server server, {
  Key? key,
  FakeTeamStorage? teamStorage,
}) async {
  await tester.pumpWidget(
    HymnApp(
      key: key,
      tokenStorage: storage,
      teamStorage: teamStorage ?? FakeTeamStorage(),
      apiClient: server.client(),
      prefetch: _noPrefetch,
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _loginScreen => find.byType(LoginScreen);
Finder get _rootScreen => find.byType(RootScreen);

Future<void> _tapLogout(WidgetTester tester) async {
  await _confirmLogout(tester);
  await tester.pumpAndSettle();
}

/// Taps the logout button and confirms the dialog, without waiting further.
Future<void> _confirmLogout(WidgetTester tester) async {
  await tester.tap(find.byKey(RootScreen.logoutButtonKey));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, '로그아웃'));
}

void _expectLoggedOut(FakeTokenStorage storage, [FakeTeamStorage? teams]) {
  expect(storage.current, isNull);
  // D:46 yes: logging out also forgets the remembered team.
  if (teams != null) expect(teams.current, isNull);
  expect(_loginScreen, findsOneWidget);
  expect(find.byKey(LoginScreen.submitButtonKey), findsOneWidget);
  expect(_rootScreen, findsNothing);
}

void main() {
  // AC-1: no stored token -> login screen, no request.
  testWidgets('AC-1 empty storage shows the login screen with no request',
      (tester) async {
    final storage = FakeTokenStorage();
    final server = _Server();

    await _pumpApp(tester, storage, server);

    expect(find.byType(AuthGate), findsOneWidget);
    expect(find.byKey(LoginScreen.submitButtonKey), findsOneWidget);
    expect(_rootScreen, findsNothing);
    expect(server.requests, isEmpty);
  });

  testWidgets('AC-1 FR-1 a throwing read() also shows the login screen',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens, failRead: true);
    final server = _Server();

    await _pumpApp(tester, storage, server);

    expect(find.byKey(LoginScreen.submitButtonKey), findsOneWidget);
    expect(_rootScreen, findsNothing);
    expect(server.requests, isEmpty);
  });

  // AC-2 / AC-5: login -> list, with the stored access token on the team path.
  testWidgets('AC-2 AC-5 logging in opens the list on teams/t1/scores',
      (tester) async {
    final storage = FakeTokenStorage();
    final server = _Server();
    await _pumpApp(tester, storage, server);

    await tester.enterText(
        find.byKey(LoginScreen.emailFieldKey), 'manual@test.com');
    await tester.enterText(find.byKey(LoginScreen.passwordFieldKey), 'password1');
    await tester.tap(find.byKey(LoginScreen.submitButtonKey));
    await tester.pumpAndSettle();

    expect(storage.current, _tokens);
    expect(_loginScreen, findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(server.to('auth/login'), hasLength(1));
    expect(server.to('teams/t1/scores'), hasLength(1));
    expect(server.to('teams/t1/scores').single.headers['authorization'],
        'Bearer a');
    expect(server.to('scores'), isEmpty);
  });

  // AC-3 / AC-5: stored token -> straight to the list on the team path.
  testWidgets('AC-3 AC-5 stored tokens skip the login screen', (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server();

    await _pumpApp(tester, storage, server,
        teamStorage: FakeTeamStorage(initial: _t1));

    expect(_loginScreen, findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(server.to('teams/t1/scores'), hasLength(1));
    expect(server.to('teams/t1/scores').single.headers['authorization'],
        'Bearer a');
    expect(server.to('scores'), isEmpty);
    expect(server.to('auth/login'), isEmpty);
  });

  // AC-5 FR-3 (F-1 AC-8, D:46 yes): 401 on the team list -> server logout,
  // tokens and remembered team wiped, login.
  testWidgets('AC-5 AC-8 teams/t1/scores 401 logs out and shows login',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(
      scores: (_) async => _json({'detail': 'token expired'}, 401),
    );

    await _pumpApp(tester, storage, server, teamStorage: teams);

    _expectLoggedOut(storage, teams);
    expect(server.to('auth/logout'), hasLength(1));
    expect(
      jsonDecode(server.to('auth/logout').single.body),
      {'refresh_token': 'r'},
    );
    expect(server.to('teams/t1/scores'), hasLength(1));
    // F-3 AC-7: logged out only after one rejected refresh.
    expect(server.to('auth/refresh'), hasLength(1));
    expect(
      jsonDecode(server.to('auth/refresh').single.body),
      {'refresh_token': 'r'},
    );
  });

  testWidgets('AC-8 401 still logs out when the server logout fails',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server(
      scores: (_) async => _json({'detail': 'token expired'}, 401),
      logout: (_) async => http.Response('boom', 500),
    );

    await _pumpApp(tester, storage, server);

    _expectLoggedOut(storage);
  });

  // AC-5 (F-1 AC-9): other failures keep the user logged in on the error screen.
  testWidgets('AC-5 AC-9 teams/t1/scores 500 keeps tokens, shows the error',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(scores: (_) async => http.Response('boom', 500));

    await _pumpApp(tester, storage, server, teamStorage: teams);

    expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
    expect(_loginScreen, findsNothing);
    expect(storage.current, _tokens);
    expect(teams.current, _t1);
    expect(server.to('auth/logout'), isEmpty);
  });

  // AC-15: the logout button revokes on the server and wipes the device.
  // D:46 yes: the remembered team is wiped too.
  testWidgets('AC-15 logout posts the refresh token, wipes, shows login',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server();
    await _pumpApp(tester, storage, server, teamStorage: teams);
    expect(_rootScreen, findsOneWidget);

    await _tapLogout(tester);

    _expectLoggedOut(storage, teams);
    final logout = server.to('auth/logout');
    expect(logout, hasLength(1));
    expect(logout.single.method, 'POST');
    expect(jsonDecode(logout.single.body), {'refresh_token': 'r'});
    expect(logout.single.headers.containsKey('authorization'), isFalse);
  });

  // AC-15 (D:406 yes): a failed server logout still logs out locally.
  final failures = <String, _Handler>{
    '500': (_) async => http.Response('boom', 500),
    '429': (_) async => _json({'detail': '요청이 너무 많습니다.'}, 429),
    'ClientException': (_) async => throw http.ClientException('offline'),
  };
  failures.forEach((name, handler) {
    testWidgets('AC-15 server logout $name still wipes and shows login',
        (tester) async {
      final storage = FakeTokenStorage(initial: _tokens);
      final server = _Server(logout: handler);
      await _pumpApp(tester, storage, server);

      await _tapLogout(tester);

      expect(server.to('auth/logout'), hasLength(1));
      _expectLoggedOut(storage);
    });
  });

  testWidgets('AC-15 an unanswered logout gives up after logoutTimeout',
      (tester) async {
    final never = Completer<http.Response>();
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server(logout: (_) => never.future);
    await _pumpApp(tester, storage, server);

    await _confirmLogout(tester);
    await tester.pump();
    await tester.pump(logoutTimeout - const Duration(seconds: 1));

    // Still waiting: list stays, tokens kept until the server call ends.
    expect(_rootScreen, findsOneWidget);
    expect(storage.current, _tokens);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(server.to('auth/logout'), hasLength(1));
    _expectLoggedOut(storage);
  });

  testWidgets('AC-15 a throwing clear() still shows the login screen',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server();
    await _pumpApp(tester, storage, server);

    storage.failClear = true;
    await _tapLogout(tester);

    expect(_loginScreen, findsOneWidget);
    expect(_rootScreen, findsNothing);
  });

  // AC-5 (F-1 AC-16): after logout, a restart starts at the login screen.
  testWidgets('AC-5 AC-16 restart after logout shows login with no list',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server();
    await _pumpApp(tester, storage, server,
        key: const ValueKey('first'), teamStorage: teams);
    await _tapLogout(tester);
    final scoresBefore = server.to('teams/t1/scores').length;
    final teamsBefore = server.to('teams').length;

    await _pumpApp(tester, storage, server,
        key: const ValueKey('restart'), teamStorage: teams);

    _expectLoggedOut(storage, teams);
    expect(server.to('teams/t1/scores'), hasLength(scoresBefore));
    expect(server.to('teams'), hasLength(teamsBefore));
  });

  testWidgets('AC-5 logging in again after logout reloads the list',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server();
    await _pumpApp(tester, storage, server);
    await _tapLogout(tester);

    await tester.enterText(
        find.byKey(LoginScreen.emailFieldKey), 'manual@test.com');
    await tester.enterText(find.byKey(LoginScreen.passwordFieldKey), 'password1');
    await tester.tap(find.byKey(LoginScreen.submitButtonKey));
    await tester.pumpAndSettle();

    expect(_rootScreen, findsOneWidget);
    expect(server.to('teams/t1/scores'), hasLength(2));
    expect(storage.current, _tokens);
  });

  group('F-3 staying logged in', () {
    const newTokens = AuthTokens(accessToken: 'a2', refreshToken: 'r2');

    List<String> paths(_Server server) =>
        server.requests.map((r) => r.url.path).toList();

    testWidgets('AC-1 an expired token on the score list is refreshed silently',
        (tester) async {
      final storage = FakeTokenStorage(initial: _tokens);
      final server = _Server(
        scores: _onlyA2([]),
        refresh: (_) async => _refreshed(),
      );

      await _pumpApp(tester, storage, server,
          teamStorage: FakeTeamStorage(initial: _t1));

      expect(_loginScreen, findsNothing);
      expect(_rootScreen, findsOneWidget);
      expect(find.byKey(RootScreen.logoutButtonKey), findsOneWidget);
      expect(paths(server), [
        '/api/teams/t1/scores',
        '/api/auth/refresh',
        '/api/teams/t1/scores',
      ]);
      expect(storage.current, newTokens);
    });

    testWidgets('AC-1 an expired token on the team list is refreshed silently',
        (tester) async {
      final storage = FakeTokenStorage(initial: _tokens);
      final server = _Server(
        teams: _onlyA2([_t1.toJson()]),
        scores: _onlyA2([]),
        refresh: (_) async => _refreshed(),
      );

      await _pumpApp(tester, storage, server);

      expect(_loginScreen, findsNothing);
      expect(find.byKey(RootScreen.logoutButtonKey), findsOneWidget);
      expect(paths(server), [
        '/api/teams',
        '/api/auth/refresh',
        '/api/teams',
        '/api/teams/t1/scores',
      ]);
    });

    // Decided: a pair that cannot be stored ends the session right away, and
    // the server logout must revoke the new pair, not the used one.
    testWidgets('AC-2 a failed token write logs out and revokes r2',
        (tester) async {
      final storage = FakeTokenStorage(initial: _tokens, failWrite: true);
      final teams = FakeTeamStorage(initial: _t1);
      final server = _Server(
        scores: _onlyA2([]),
        refresh: (_) async => _refreshed(),
      );

      await _pumpApp(tester, storage, server, teamStorage: teams);

      _expectLoggedOut(storage, teams);
      expect(server.to('teams/t1/scores'), hasLength(1));
      expect(server.to('auth/refresh'), hasLength(1));
      expect(server.to('auth/logout'), hasLength(1));
      expect(jsonDecode(server.to('auth/logout').single.body),
          {'refresh_token': 'r2'});
    });

    testWidgets('AC-4 a 401 on the retry logs out without a second refresh',
        (tester) async {
      final storage = FakeTokenStorage(initial: _tokens);
      final teams = FakeTeamStorage(initial: _t1);
      final server = _Server(
        scores: (_) async => _expired(),
        refresh: (_) async => _refreshed(),
      );

      await _pumpApp(tester, storage, server, teamStorage: teams);

      _expectLoggedOut(storage, teams);
      expect(server.to('teams/t1/scores'), hasLength(2));
      expect(server.to('auth/refresh'), hasLength(1));
      expect(server.to('auth/logout'), hasLength(1));
    });

    testWidgets('AC-7 an empty refresh token logs out without a refresh',
        (tester) async {
      final storage = FakeTokenStorage(
        initial: const AuthTokens(accessToken: 'a', refreshToken: ''),
      );
      final teams = FakeTeamStorage(initial: _t1);
      final server = _Server(scores: (_) async => _expired());

      await _pumpApp(tester, storage, server, teamStorage: teams);

      _expectLoggedOut(storage, teams);
      expect(server.to('auth/refresh'), isEmpty);
    });

    final passing = <String, _Handler>{
      'ClientException': (_) async => throw http.ClientException('offline'),
      'no answer': (_) => Completer<http.Response>().future,
      '500': (_) async => http.Response('boom', 500),
      '429': (_) async => _json({'detail': '요청이 너무 많습니다.'}, 429),
      '200 without a pair': (_) async => _json({'ok': true}),
    };
    passing.forEach((name, failure) {
      testWidgets('AC-9 AC-10 refresh $name keeps the login; 다시 시도 recovers',
          (tester) async {
        var refresh = failure;
        final storage = FakeTokenStorage(initial: _tokens);
        final teams = FakeTeamStorage(initial: _t1);
        final server = _Server(
          scores: _onlyA2([]),
          refresh: (request) => refresh(request),
        );

        await _pumpApp(tester, storage, server, teamStorage: teams);

        expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
        expect(find.text('다시 시도'), findsOneWidget);
        expect(_loginScreen, findsNothing);
        expect(storage.current, _tokens);
        expect(teams.current, _t1);
        expect(server.to('auth/logout'), isEmpty);
        expect(server.to('teams/t1/scores'), hasLength(1));

        refresh = (_) async => _refreshed();
        await tester.tap(find.text('다시 시도'));
        await tester.pumpAndSettle();

        expect(find.text('악보를 불러오지 못했어요'), findsNothing);
        expect(find.byKey(RootScreen.logoutButtonKey), findsOneWidget);
        expect(server.to('auth/refresh'), hasLength(2));
        expect(storage.current, newTokens);
      });
    });

    // The gate must reopen the session on login, or this 401 is never settled.
    testWidgets('AC-12 a login after a logout can refresh again',
        (tester) async {
      var expired = false;
      final storage = FakeTokenStorage(initial: _tokens);
      final server = _Server(
        scores: (request) async =>
            expired ? await _onlyA2([])(request) : _json([]),
        refresh: (_) async => _refreshed(),
      );
      await _pumpApp(tester, storage, server);
      await _tapLogout(tester);
      expired = true;

      await tester.enterText(
          find.byKey(LoginScreen.emailFieldKey), 'manual@test.com');
      await tester.enterText(
          find.byKey(LoginScreen.passwordFieldKey), 'password1');
      await tester.tap(find.byKey(LoginScreen.submitButtonKey));
      await tester.pumpAndSettle();

      expect(find.byKey(RootScreen.logoutButtonKey), findsOneWidget);
      expect(server.to('auth/refresh'), hasLength(1));
      expect(storage.current, newTokens);
    });
  });
}
