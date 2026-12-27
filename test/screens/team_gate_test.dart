import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/app.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/team_summary.dart';
import 'package:hymn_app/screens/join_team_screen.dart';
import 'package:hymn_app/screens/login_screen.dart';
import 'package:hymn_app/screens/no_team_screen.dart';
import 'package:hymn_app/screens/root_screen.dart';
import 'package:hymn_app/screens/team_gate.dart';
import 'package:hymn_app/screens/team_pick_screen.dart';
import 'package:hymn_app/widgets/team_selector.dart';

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
const _t2 = TeamSummary(
  id: 't2',
  name: '청년부',
  churchId: 'c2',
  churchName: '사랑교회',
  role: 'leader',
);
const _t3 = TeamSummary(
  id: 't3',
  name: '성가대',
  churchId: 'c1',
  churchName: '은혜교회',
  role: 'member',
);

typedef _Handler = Future<http.Response> Function(http.Request request);

http.Response _json(Object payload, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(payload)),
      status,
      headers: {'content-type': 'application/json'},
    );

http.Response _teams(List<TeamSummary> teams) =>
    _json(teams.map((t) => t.toJson()).toList());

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

final _teamScoresPath = RegExp(r'^/api/teams/([^/]+)/scores$');

/// Fake server: routes by path and records every request.
/// POST /auth/refresh is rejected (401) unless [refresh] says otherwise.
class _Server {
  _Server({
    _Handler? teams,
    _Handler? join,
    Map<String, _Handler>? scores,
    _Handler? login,
    _Handler? logout,
    _Handler? refresh,
  })  : refresh = refresh ?? ((_) async => _expired()),
        teams = teams ?? ((_) async => _teams([_t1])),
        join = join ?? ((_) async => _json(_t2.toJson(), 201)),
        scores = scores ?? const {},
        login = login ?? ((_) async => _loginOk()),
        logout = logout ?? ((_) async => http.Response('', 204));

  final _Handler teams;
  final _Handler join;

  /// Per team id; a missing id answers an empty list.
  final Map<String, _Handler> scores;
  final _Handler login;
  final _Handler logout;
  final _Handler refresh;
  final List<http.Request> requests = [];

  List<http.Request> to(String path) =>
      requests.where((r) => r.url.path == '/api/$path').toList();

  /// Requests to any team's scores path.
  List<http.Request> get teamScores =>
      requests.where((r) => _teamScoresPath.hasMatch(r.url.path)).toList();

  ApiClient client() => ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) {
          requests.add(request);
          final path = request.url.path;
          switch (path) {
            case '/api/teams':
              return teams(request);
            case '/api/teams/join':
              return join(request);
            case '/api/auth/login':
              return login(request);
            case '/api/auth/logout':
              return logout(request);
            case '/api/auth/refresh':
              return refresh(request);
          }
          final match = _teamScoresPath.firstMatch(path);
          if (match != null) {
            final id = Uri.decodeComponent(match.group(1)!);
            return (scores[id] ?? (_) async => _json([]))(request);
          }
          return Future.value(http.Response('not found', 404));
        }),
      );
}

/// Answers [responses] in order, repeating the last one after that.
_Handler _sequence(List<http.Response> responses) {
  var i = 0;
  return (_) async {
    final response = responses[i < responses.length ? i : responses.length - 1];
    i++;
    return response;
  };
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required FakeTokenStorage tokens,
  required FakeTeamStorage teams,
  required _Server server,
  Key? key,
}) async {
  await tester.pumpWidget(
    HymnApp(
      key: key,
      tokenStorage: tokens,
      teamStorage: teams,
      apiClient: server.client(),
      prefetch: (_) async {},
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _login(WidgetTester tester) async {
  await tester.enterText(
      find.byKey(LoginScreen.emailFieldKey), 'manual@test.com');
  await tester.enterText(find.byKey(LoginScreen.passwordFieldKey), 'password1');
  await tester.tap(find.byKey(LoginScreen.submitButtonKey));
  await tester.pumpAndSettle();
}

/// Taps [button] and confirms the dialog.
Future<void> _logout(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, '로그아웃'));
  await tester.pumpAndSettle();
}

Future<void> _openSelector(WidgetTester tester) async {
  await tester.tap(find.byKey(TeamSelector.buttonKey));
  await tester.pumpAndSettle();
}

Future<void> _joinWith(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(JoinTeamForm.codeFieldKey), code);
  await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
  await tester.pumpAndSettle();
}

Finder get _rootScreen => find.byType(RootScreen);
Finder get _pickScreen => find.byType(TeamPickScreen);
Finder get _noTeamScreen => find.byType(NoTeamScreen);
Finder get _loginScreen => find.byType(LoginScreen);

String _rootTeamId(WidgetTester tester) =>
    tester.widget<RootScreen>(_rootScreen).team.id;

Finder _selectorShows(String label) => find.descendant(
      of: find.byKey(TeamSelector.buttonKey),
      matching: find.text(label),
    );

/// AC-5: no flow may fall back to the team-less /scores path.
void _expectNoPlainScores(_Server server) {
  expect(server.to('scores'), isEmpty);
}

void main() {
  group('teamLanding', () {
    test('AC-18 no team -> none', () {
      expect(teamLanding(const []), TeamLanding.none);
    });

    test('AC-2 AC-10 one team -> single', () {
      expect(teamLanding(const [_t1]), TeamLanding.single);
    });

    test('AC-3 two or more teams -> pick', () {
      expect(teamLanding(const [_t1, _t2]), TeamLanding.pick);
      expect(teamLanding(const [_t1, _t2, _t3]), TeamLanding.pick);
    });
  });

  group('afterAlreadyMember', () {
    test('AC-16 no team -> none', () {
      expect(afterAlreadyMember(const []), TeamLanding.none);
    });

    test('AC-16 one team -> pick, never straight to the list', () {
      expect(afterAlreadyMember(const [_t1]), TeamLanding.pick);
    });

    test('AC-16 two teams -> pick', () {
      expect(afterAlreadyMember(const [_t1, _t2]), TeamLanding.pick);
    });
  });

  // AC-1: after login the app asks for my teams with the new token.
  testWidgets('AC-1 login requests GET /teams once with Bearer a',
      (tester) async {
    final tokens = FakeTokenStorage();
    final teams = FakeTeamStorage();
    final server = _Server();
    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);
    expect(server.to('teams'), isEmpty);

    await _login(tester);

    expect(find.byType(TeamGate), findsOneWidget);
    expect(server.to('teams'), hasLength(1));
    expect(server.to('teams').single.method, 'GET');
    expect(server.to('teams').single.headers['authorization'], 'Bearer a');
    _expectNoPlainScores(server);
  });

  // FR-4: a 401 on GET /teams logs out like the list 401.
  testWidgets('AC-1 GET /teams 401 logs out on the server and shows login',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage();
    final server = _Server(
      teams: (_) async => _json({'detail': 'token expired'}, 401),
    );

    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    expect(server.to('teams'), hasLength(1));
    expect(server.to('auth/refresh'), hasLength(1));
    expect(server.to('auth/logout'), hasLength(1));
    expect(jsonDecode(server.to('auth/logout').single.body),
        {'refresh_token': 'r'});
    expect(tokens.current, isNull);
    expect(_loginScreen, findsOneWidget);
    expect(_rootScreen, findsNothing);
    expect(server.teamScores, isEmpty);
  });

  // PRD 5: any other failure keeps the user in, with a retry.
  testWidgets('AC-1 GET /teams 500 shows the error; 다시 시도 asks again',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage();
    final server = _Server(
      teams: _sequence([http.Response('boom', 500), _teams([_t1])]),
    );

    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(tokens.current, _tokens);
    expect(server.to('auth/logout'), isEmpty);
    expect(server.teamScores, isEmpty);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(server.to('teams'), hasLength(2));
    expect(_rootScreen, findsOneWidget);
    expect(server.to('teams/t1/scores'), hasLength(1));
  });

  final loggedInScreens = <String, _Handler>{
    'the team error screen': (_) async => http.Response('boom', 500),
    'the team pick screen': (_) async => _teams([_t1, _t2]),
  };
  loggedInScreens.forEach((name, teams) {
    testWidgets('A9 $name can log out', (tester) async {
      final tokens = FakeTokenStorage(initial: _tokens);
      final server = _Server(teams: teams);
      await _pumpApp(tester,
          tokens: tokens, teams: FakeTeamStorage(), server: server);

      await _logout(tester, find.widgetWithText(TextButton, '로그아웃'));

      expect(server.to('auth/logout'), hasLength(1));
      expect(tokens.current, isNull);
      expect(_loginScreen, findsOneWidget);
    });
  });

  testWidgets('AC-1 a malformed GET /teams body shows the error screen',
      (tester) async {
    final server = _Server(teams: (_) async => _json({'items': []}));

    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: FakeTeamStorage(),
        server: server);

    expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(_rootScreen, findsNothing);
  });

  // AC-2: one team -> straight to its list.
  testWidgets('AC-2 login with one team opens its list without picking',
      (tester) async {
    final tokens = FakeTokenStorage();
    final teams = FakeTeamStorage();
    final server = _Server(teams: (_) async => _teams([_t1]));
    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    await _login(tester);

    expect(_pickScreen, findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't1');
    expect(server.to('teams/t1/scores'), hasLength(1));
    expect(server.to('teams/t1/scores').single.headers['authorization'],
        'Bearer a');
    _expectNoPlainScores(server);
  });

  // AC-3 (F-5 AC-5): two teams -> pick screen grouped by church, no list
  // request.
  testWidgets('AC-3 login with two teams shows the pick screen',
      (tester) async {
    final tokens = FakeTokenStorage();
    final teams = FakeTeamStorage();
    final server = _Server(teams: (_) async => _teams([_t1, _t2]));
    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    await _login(tester);

    expect(_pickScreen, findsOneWidget);
    expect(_rootScreen, findsNothing);
    expect(find.text('은혜교회'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(TeamPickScreen.optionKey('t1')),
        matching: find.text('찬양팀'),
      ),
      findsOneWidget,
    );
    expect(find.text('사랑교회'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(TeamPickScreen.optionKey('t2')),
        matching: find.text('청년부'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(TeamPickScreen.optionKey('t1')), findsOneWidget);
    expect(find.byKey(TeamPickScreen.optionKey('t2')), findsOneWidget);
    expect(server.teamScores, isEmpty);
    expect(teams.current, isNull);
    _expectNoPlainScores(server);
  });

  testWidgets('AC-3 a team with an empty church name shows the team name',
      (tester) async {
    const bare = TeamSummary(
      id: 't9',
      name: '새가족팀',
      churchId: 'c9',
      churchName: '',
      role: 'member',
    );
    final server = _Server(teams: (_) async => _teams([_t1, bare]));

    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: FakeTeamStorage(),
        server: server);

    expect(find.text('새가족팀'), findsOneWidget);
    expect(find.text(' · 새가족팀'), findsNothing);
  });

  // AC-4 / AC-7: picking a team remembers it and opens its list.
  testWidgets('AC-4 AC-7 picking t2 opens its list and remembers t2',
      (tester) async {
    final tokens = FakeTokenStorage();
    final teams = FakeTeamStorage();
    final server = _Server(teams: (_) async => _teams([_t1, _t2]));
    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);
    await _login(tester);

    await tester.tap(find.byKey(TeamPickScreen.optionKey('t2')));
    await tester.pumpAndSettle();

    expect(_pickScreen, findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't2');
    expect(server.to('teams/t2/scores'), hasLength(1));
    expect(server.to('teams/t1/scores'), isEmpty);
    expect(teams.current, _t2);
    expect(_selectorShows('사랑교회 · 청년부'), findsOneWidget);
    _expectNoPlainScores(server);
  });

  // AC-7: the single-team landing also remembers the team.
  testWidgets('AC-7 AC-2 the single team is remembered', (tester) async {
    final teams = FakeTeamStorage();
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: _Server(teams: (_) async => _teams([_t1])));

    expect(teams.current, _t1);
  });

  testWidgets('AC-7 a throwing team read falls back to GET /teams',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t2, failRead: true);
    final server = _Server(teams: (_) async => _teams([_t1]));

    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    expect(server.to('teams'), hasLength(1));
    expect(server.to('teams/t2/scores'), isEmpty);
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't1');
    expect(server.to('teams/t1/scores'), hasLength(1));
  });

  testWidgets('AC-7 a throwing team write still opens the list',
      (tester) async {
    final teams = FakeTeamStorage(failWrite: true);
    final server = _Server(teams: (_) async => _teams([_t1, _t2]));
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    await tester.tap(find.byKey(TeamPickScreen.optionKey('t2')));
    await tester.pumpAndSettle();

    expect(teams.writeCount, greaterThan(0));
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't2');
    expect(server.to('teams/t2/scores'), hasLength(1));
  });

  // AC-7 (D:46 yes): logging out forgets the team.
  testWidgets('AC-7 the logout button also clears the remembered team',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server();
    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);
    expect(_rootScreen, findsOneWidget);

    await _logout(tester, find.byKey(RootScreen.logoutButtonKey));

    expect(server.to('auth/logout'), hasLength(1));
    expect(tokens.current, isNull);
    expect(teams.current, isNull);
    expect(teams.clearCount, greaterThan(0));
    expect(_loginScreen, findsOneWidget);
  });

  testWidgets('AC-7 a list 401 also clears the remembered team',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(scores: {
      't1': (_) async => _json({'detail': 'token expired'}, 401),
    });

    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    expect(server.to('auth/logout'), hasLength(1));
    expect(tokens.current, isNull);
    expect(teams.current, isNull);
    expect(_loginScreen, findsOneWidget);
  });

  testWidgets('AC-7 a throwing team clear still shows the login screen',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t1, failClear: true);
    final server = _Server();
    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    await _logout(tester, find.byKey(RootScreen.logoutButtonKey));

    expect(tokens.current, isNull);
    expect(_loginScreen, findsOneWidget);
    expect(_rootScreen, findsNothing);
  });

  testWidgets('AC-7 logging in after logout asks for the teams again',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t2);
    final server = _Server(teams: (_) async => _teams([_t1, _t2]));
    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);
    expect(server.to('teams'), isEmpty);

    await _logout(tester, find.byKey(RootScreen.logoutButtonKey));
    await _login(tester);

    expect(server.to('teams'), hasLength(1));
    expect(_pickScreen, findsOneWidget);
  });

  // AC-8 (D:45 yes): a remembered team skips GET /teams entirely.
  testWidgets('AC-8 restart with remembered t2 requests only its scores',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t2);
    final server = _Server(teams: (_) async => _teams([_t1, _t2]));

    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    expect(_pickScreen, findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't2');
    expect(server.requests.map((r) => r.url.path), ['/api/teams/t2/scores']);
    expect(server.requests.single.headers['authorization'], 'Bearer a');
    expect(_selectorShows('사랑교회 · 청년부'), findsOneWidget);
    expect(teams.current, _t2);
  });

  // AC-9: the remembered team is gone -> forget it and land again.
  testWidgets('AC-9 404 on t2 with one team left lands on t1 and remembers it',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t2);
    final server = _Server(
      teams: (_) async => _teams([_t1]),
      scores: {
        't2': (_) async => _json({'detail': '팀을 찾을 수 없습니다.'}, 404),
      },
    );

    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    expect(server.to('teams/t2/scores'), hasLength(1));
    expect(server.to('teams'), hasLength(1));
    expect(teams.current, _t1);
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't1');
    expect(server.to('teams/t1/scores'), hasLength(1));
    expect(tokens.current, _tokens);
    expect(server.to('auth/logout'), isEmpty);
    _expectNoPlainScores(server);
  });

  testWidgets('AC-9 404 on t2 with two teams left shows the pick screen',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t2);
    final server = _Server(
      teams: (_) async => _teams([_t1, _t3]),
      scores: {
        't2': (_) async => _json({'detail': '팀을 찾을 수 없습니다.'}, 404),
      },
    );

    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    expect(_pickScreen, findsOneWidget);
    expect(_rootScreen, findsNothing);
    expect(find.byKey(TeamPickScreen.optionKey('t1')), findsOneWidget);
    expect(find.byKey(TeamPickScreen.optionKey('t3')), findsOneWidget);
    expect(teams.current, isNull);
    expect(tokens.current, _tokens);
    expect(server.to('auth/logout'), isEmpty);
  });

  testWidgets('AC-9 404 on t2 with no team left shows the no-team screen',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t2);
    final server = _Server(
      teams: (_) async => _teams([]),
      scores: {
        't2': (_) async => _json({'detail': '팀을 찾을 수 없습니다.'}, 404),
      },
    );

    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    expect(_noTeamScreen, findsOneWidget);
    expect(teams.current, isNull);
  });

  // AC-10: logged in, nothing remembered, one team -> its list directly.
  testWidgets('AC-10 restart without memory and one team opens its list',
      (tester) async {
    final teams = FakeTeamStorage();
    final server = _Server(teams: (_) async => _teams([_t1]));

    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    expect(_pickScreen, findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't1');
    expect(server.requests.map((r) => r.url.path),
        ['/api/teams', '/api/teams/t1/scores']);
  });

  // AC-11: the selector shows the current team.
  testWidgets('AC-11 the list shows the current team in the selector',
      (tester) async {
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: FakeTeamStorage(initial: _t1),
        server: _Server());

    expect(find.byKey(TeamSelector.buttonKey), findsOneWidget);
    expect(_selectorShows('은혜교회 · 찬양팀'), findsOneWidget);
  });

  // AC-12 / AC-13: switching teams through the selector.
  testWidgets('AC-12 AC-13 switching to t2 reloads the list for t2',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(teams: (_) async => _teams([_t1, _t2]));
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);
    expect(server.to('teams'), isEmpty);

    await _openSelector(tester);

    expect(server.to('teams'), hasLength(1));
    expect(find.byKey(TeamSelector.optionKey('t1')), findsOneWidget);
    expect(find.byKey(TeamSelector.optionKey('t2')), findsOneWidget);
    expect(find.byKey(TeamSelector.joinOptionKey), findsOneWidget);

    await tester.tap(find.byKey(TeamSelector.optionKey('t2')));
    await tester.pumpAndSettle();

    expect(server.to('teams/t2/scores'), hasLength(1));
    expect(server.to('teams/t1/scores'), hasLength(1));
    expect(_rootTeamId(tester), 't2');
    expect(_selectorShows('사랑교회 · 청년부'), findsOneWidget);
    expect(teams.current, _t2);
    _expectNoPlainScores(server);
  });

  testWidgets('AC-13 picking the current team does not reload the list',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(teams: (_) async => _teams([_t1, _t2]));
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    await _openSelector(tester);
    await tester.tap(find.byKey(TeamSelector.optionKey('t1')));
    await tester.pumpAndSettle();

    expect(server.to('teams/t1/scores'), hasLength(1));
    expect(server.to('teams/t2/scores'), isEmpty);
    expect(_rootTeamId(tester), 't1');
    expect(teams.current, _t1);
  });

  testWidgets('AC-13 a selected team that answers 404 is handled like AC-9',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(
      teams: (_) async => _teams([_t1, _t2]),
      scores: {
        't2': (_) async => _json({'detail': '팀을 찾을 수 없습니다.'}, 404),
      },
    );
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    await _openSelector(tester);
    await tester.tap(find.byKey(TeamSelector.optionKey('t2')));
    await tester.pumpAndSettle();

    expect(server.to('teams/t2/scores'), hasLength(1));
    expect(server.to('teams'), hasLength(2));
    expect(_pickScreen, findsOneWidget);
    expect(teams.current, isNull);
    expect(server.to('auth/logout'), isEmpty);
  });

  testWidgets('AC-12 a 401 in the selector sheet logs out', (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(
      teams: (_) async => _json({'detail': 'token expired'}, 401),
    );
    await _pumpApp(tester, tokens: tokens, teams: teams, server: server);

    await _openSelector(tester);

    expect(server.to('auth/refresh'), hasLength(1));
    expect(server.to('auth/logout'), hasLength(1));
    expect(tokens.current, isNull);
    expect(teams.current, isNull);
    expect(_loginScreen, findsOneWidget);
  });

  // AC-14 / AC-15: joining from the selector.
  testWidgets('AC-14 AC-15 joining t2 from the selector opens t2',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(teams: (_) async => _teams([_t1]));
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    await _openSelector(tester);
    await tester.tap(find.byKey(TeamSelector.joinOptionKey));
    await tester.pumpAndSettle();
    expect(find.byType(JoinTeamScreen), findsOneWidget);
    expect(find.byKey(JoinTeamForm.codeFieldKey), findsOneWidget);

    await _joinWith(tester, 'abc123');

    final join = server.to('teams/join');
    expect(join, hasLength(1));
    expect(join.single.method, 'POST');
    expect(jsonDecode(join.single.body), {'join_code': 'abc123'});
    expect(join.single.headers['authorization'], 'Bearer a');
    expect(find.byType(JoinTeamScreen), findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't2');
    expect(server.to('teams/t2/scores'), hasLength(1));
    expect(teams.current, _t2);
    expect(_selectorShows('사랑교회 · 청년부'), findsOneWidget);
    _expectNoPlainScores(server);
  });

  // AC-16: 409 -> snackbar, refetch, always the pick screen when >= 1 team.
  testWidgets('AC-16 (a) 409 with [t1, t2] shows the pick screen',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(
      teams: (_) async => _teams([_t1, _t2]),
      join: (_) async => _json({'detail': '이미 속한 팀입니다.'}, 409),
    );
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);
    await _openSelector(tester);
    await tester.tap(find.byKey(TeamSelector.joinOptionKey));
    await tester.pumpAndSettle();
    final teamsBefore = server.to('teams').length;
    final scoresBefore = server.teamScores.length;

    await _joinWith(tester, 'abc123');

    expect(find.text('이미 속한 팀입니다.'), findsWidgets);
    expect(server.to('teams'), hasLength(teamsBefore + 1));
    expect(find.byType(JoinTeamScreen), findsNothing);
    expect(_pickScreen, findsOneWidget);
    expect(find.byKey(TeamPickScreen.optionKey('t1')), findsOneWidget);
    expect(find.byKey(TeamPickScreen.optionKey('t2')), findsOneWidget);
    expect(server.teamScores, hasLength(scoresBefore));
    expect(teams.current, _t1);
  });

  testWidgets('AC-16 (b) 409 for a one-team account still shows the pick screen',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(
      teams: (_) async => _teams([_t1]),
      join: (_) async => _json({'detail': '이미 속한 팀입니다.'}, 409),
    );
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);
    await _openSelector(tester);
    await tester.tap(find.byKey(TeamSelector.joinOptionKey));
    await tester.pumpAndSettle();
    final teamsBefore = server.to('teams').length;
    final scoresBefore = server.teamScores.length;

    await _joinWith(tester, 'abc123');

    expect(find.text('이미 속한 팀입니다.'), findsWidgets);
    expect(server.to('teams'), hasLength(teamsBefore + 1));
    expect(find.byType(JoinTeamScreen), findsNothing);
    expect(_pickScreen, findsOneWidget);
    expect(find.byKey(TeamPickScreen.optionKey('t1')), findsOneWidget);
    expect(_rootScreen, findsNothing);
    expect(server.teamScores, hasLength(scoresBefore));
    expect(teams.current, _t1);
  });

  testWidgets('AC-16 (c) 409 on the no-team screen with [t1] shows pick',
      (tester) async {
    final teams = FakeTeamStorage();
    final server = _Server(
      teams: _sequence([_teams([]), _teams([_t1])]),
      join: (_) async => _json({'detail': '이미 속한 팀입니다.'}, 409),
    );
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);
    expect(_noTeamScreen, findsOneWidget);

    await _joinWith(tester, 'abc123');

    expect(find.text('이미 속한 팀입니다.'), findsWidgets);
    expect(server.to('teams'), hasLength(2));
    expect(_noTeamScreen, findsNothing);
    expect(_pickScreen, findsOneWidget);
    expect(find.byKey(TeamPickScreen.optionKey('t1')), findsOneWidget);
    expect(_rootScreen, findsNothing);
    expect(server.teamScores, isEmpty);
    expect(teams.current, isNull);
  });

  testWidgets('AC-16 409 and still no team stays on the no-team screen',
      (tester) async {
    final server = _Server(
      teams: (_) async => _teams([]),
      join: (_) async => _json({'detail': '이미 속한 팀입니다.'}, 409),
    );
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: FakeTeamStorage(),
        server: server);

    await _joinWith(tester, 'abc123');

    expect(server.to('teams'), hasLength(2));
    expect(_noTeamScreen, findsOneWidget);
    expect(_pickScreen, findsNothing);
  });

  // AC-17: other join failures keep the screen and the memory.
  testWidgets('AC-17 a 403 from the selector join keeps screen and memory',
      (tester) async {
    final teams = FakeTeamStorage(initial: _t1);
    final server = _Server(
      join: (_) async => _json(
          {'detail': '초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.'}, 403),
    );
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);
    await _openSelector(tester);
    await tester.tap(find.byKey(TeamSelector.joinOptionKey));
    await tester.pumpAndSettle();
    final teamsBefore = server.to('teams').length;

    await _joinWith(tester, 'wrong');

    expect(find.byType(JoinTeamScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(JoinTeamForm.errorTextKey),
        matching: find.text('초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.'),
        matchRoot: true,
      ),
      findsOneWidget,
    );
    expect(teams.current, _t1);
    expect(server.to('teams'), hasLength(teamsBefore));
  });

  // Changed by F-3 AC-7: a join 401 used to show its detail and stay.
  testWidgets('F-3 AC-7 a join 401 with a rejected refresh goes to login',
      (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final server = _Server(
      teams: (_) async => _teams([]),
      join: (_) async => _json({'detail': '토큰이 만료되었습니다.'}, 401),
    );
    await _pumpApp(tester,
        tokens: tokens, teams: FakeTeamStorage(), server: server);

    await _joinWith(tester, 'abc123');

    expect(find.text('토큰이 만료되었습니다.'), findsNothing);
    expect(_noTeamScreen, findsNothing);
    expect(_loginScreen, findsOneWidget);
    expect(server.to('teams/join'), hasLength(1));
    expect(server.to('auth/refresh'), hasLength(1));
    expect(server.to('auth/logout'), hasLength(1));
    expect(jsonDecode(server.to('auth/logout').single.body),
        {'refresh_token': 'r'});
    expect(tokens.current, isNull);
  });

  // AC-18: no team -> only the message, the join form and logout.
  testWidgets('AC-18 no team shows 속한 팀이 없습니다, the join form and logout',
      (tester) async {
    final server = _Server(teams: (_) async => _teams([]));

    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: FakeTeamStorage(),
        server: server);

    expect(_noTeamScreen, findsOneWidget);
    expect(find.text('속한 팀이 없습니다'), findsOneWidget);
    expect(find.byKey(JoinTeamForm.codeFieldKey), findsOneWidget);
    expect(find.byKey(NoTeamScreen.logoutButtonKey), findsOneWidget);
    expect(_rootScreen, findsNothing);
    expect(_pickScreen, findsNothing);
    expect(find.byKey(TeamSelector.buttonKey), findsNothing);
    expect(server.teamScores, isEmpty);
  });

  testWidgets('AC-18 the no-team logout button logs out', (tester) async {
    final tokens = FakeTokenStorage(initial: _tokens);
    final server = _Server(teams: (_) async => _teams([]));
    await _pumpApp(tester,
        tokens: tokens, teams: FakeTeamStorage(), server: server);

    await _logout(tester, find.byKey(NoTeamScreen.logoutButtonKey));

    expect(server.to('auth/logout'), hasLength(1));
    expect(tokens.current, isNull);
    expect(_loginScreen, findsOneWidget);
    expect(_noTeamScreen, findsNothing);
  });

  // AC-19: joining from the no-team screen opens that team.
  testWidgets('AC-19 joining t1 from the no-team screen opens t1',
      (tester) async {
    final teams = FakeTeamStorage();
    final server = _Server(
      teams: (_) async => _teams([]),
      join: (_) async => _json(_t1.toJson(), 201),
    );
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: teams,
        server: server);

    await _joinWith(tester, 'abc123');

    expect(server.to('teams/join'), hasLength(1));
    expect(_noTeamScreen, findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(_rootTeamId(tester), 't1');
    expect(server.to('teams/t1/scores'), hasLength(1));
    expect(teams.current, _t1);
    _expectNoPlainScores(server);
  });

  testWidgets('AC-19 a blank code on the no-team screen sends nothing',
      (tester) async {
    final server = _Server(teams: (_) async => _teams([]));
    await _pumpApp(tester,
        tokens: FakeTokenStorage(initial: _tokens),
        teams: FakeTeamStorage(),
        server: server);

    await _joinWith(tester, '  ');

    expect(server.to('teams/join'), isEmpty);
    expect(find.text('초대 코드를 입력해 주세요'), findsOneWidget);
    expect(_noTeamScreen, findsOneWidget);
  });

  group('F-3 staying logged in', () {
    const relogin = AuthTokens(accessToken: 'b', refreshToken: 'rb');

    Finder joinError(String message) => find.descendant(
          of: find.byKey(JoinTeamForm.errorTextKey),
          matching: find.text(message),
          matchRoot: true,
        );

    testWidgets('AC-7 a join 401 from the selector leaves no join screen',
        (tester) async {
      final tokens = FakeTokenStorage(initial: _tokens);
      final teams = FakeTeamStorage(initial: _t1);
      final server = _Server(join: (_) async => _expired());
      await _pumpApp(tester, tokens: tokens, teams: teams, server: server);
      await _openSelector(tester);
      await tester.tap(find.byKey(TeamSelector.joinOptionKey));
      await tester.pumpAndSettle();
      expect(find.byType(JoinTeamScreen), findsOneWidget);

      await _joinWith(tester, 'abc123');

      expect(find.byType(JoinTeamScreen), findsNothing);
      expect(_loginScreen, findsOneWidget);
      expect(_rootScreen, findsNothing);
      expect(server.to('auth/refresh'), hasLength(1));
      expect(server.to('auth/logout'), hasLength(1));
      expect(tokens.current, isNull);
      expect(teams.current, isNull);
    });

    testWidgets('AC-3 a join with an expired token opens the joined team',
        (tester) async {
      final tokens = FakeTokenStorage(initial: _tokens);
      final server = _Server(
        teams: (_) async => _teams([]),
        join: (request) async =>
            request.headers['authorization'] == 'Bearer a2'
                ? _json(_t1.toJson(), 201)
                : _expired(),
        refresh: (_) async => _refreshed(),
      );
      await _pumpApp(tester,
          tokens: tokens, teams: FakeTeamStorage(), server: server);

      await _joinWith(tester, 'abc123');

      expect(_rootScreen, findsOneWidget);
      expect(_rootTeamId(tester), 't1');
      expect(server.to('teams/join'), hasLength(2));
      expect(server.to('auth/refresh'), hasLength(1));
    });

    final passing = <String, _Handler>{
      '500': (_) async => http.Response('boom', 500),
      'ClientException': (_) async => throw http.ClientException('offline'),
    };
    passing.forEach((name, failure) {
      testWidgets('AC-9 AC-10 GET /teams with refresh $name can be retried',
          (tester) async {
        var refresh = failure;
        final tokens = FakeTokenStorage(initial: _tokens);
        final server = _Server(
          teams: (request) async =>
              request.headers['authorization'] == 'Bearer a2'
                  ? _teams([_t1])
                  : _expired(),
          refresh: (request) => refresh(request),
        );

        await _pumpApp(tester,
            tokens: tokens, teams: FakeTeamStorage(), server: server);

        expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
        expect(find.text('다시 시도'), findsOneWidget);
        expect(_loginScreen, findsNothing);
        expect(tokens.current, _tokens);
        expect(server.to('auth/logout'), isEmpty);

        refresh = (_) async => _refreshed();
        await tester.tap(find.text('다시 시도'));
        await tester.pumpAndSettle();

        expect(_rootScreen, findsOneWidget);
        expect(_rootTeamId(tester), 't1');
        expect(server.to('auth/refresh'), hasLength(2));
      });

      testWidgets('AC-9 the no-team join with refresh $name stays on the form',
          (tester) async {
        final tokens = FakeTokenStorage(initial: _tokens);
        final server = _Server(
          teams: (_) async => _teams([]),
          join: (_) async => _expired(),
          refresh: failure,
        );
        await _pumpApp(tester,
            tokens: tokens, teams: FakeTeamStorage(), server: server);

        await _joinWith(tester, 'abc123');

        expect(joinError('서버에 연결할 수 없습니다'), findsOneWidget);
        expect(_noTeamScreen, findsOneWidget);
        expect(_loginScreen, findsNothing);
        expect(tokens.current, _tokens);
        expect(server.to('auth/logout'), isEmpty);
      });
    });

    /// No-team screen -> 합류 -> refresh held in [hold] -> 로그아웃.
    Future<_Server> logoutDuringRefresh(
      WidgetTester tester,
      FakeTokenStorage tokens,
      Completer<http.Response> hold,
    ) async {
      final server = _Server(
        teams: (_) async => _teams([]),
        join: (_) async => _expired(),
        login: (_) async => _json({
          'tokens': {'access_token': 'b', 'refresh_token': 'rb'},
          'user': {'id': 'u2', 'email': 'manual@test.com'},
        }),
        refresh: (_) => hold.future,
      );
      await _pumpApp(tester,
          tokens: tokens, teams: FakeTeamStorage(), server: server);
      await _joinWith(tester, 'abc123');
      expect(server.to('auth/refresh'), hasLength(1));

      await _logout(tester, find.byKey(NoTeamScreen.logoutButtonKey));
      expect(_loginScreen, findsOneWidget);
      expect(tokens.current, isNull);
      return server;
    }

    testWidgets('AC-11 a refresh that answers after logout stores nothing',
        (tester) async {
      final tokens = FakeTokenStorage(initial: _tokens);
      final hold = Completer<http.Response>();
      final server = await logoutDuringRefresh(tester, tokens, hold);

      hold.complete(_refreshed());
      await tester.pumpAndSettle();

      expect(tokens.current, isNull);
      expect(tokens.writeCount, 0);
      expect(_loginScreen, findsOneWidget);
      expect(server.to('teams/join'), hasLength(1));
      expect(server.to('auth/logout'), hasLength(1));
    });

    final lateAnswers = <String, http.Response Function()>{
      '200': _refreshed,
      '401': _expired,
    };
    lateAnswers.forEach((name, answer) {
      testWidgets('AC-12 an old refresh $name leaves the new login alone',
          (tester) async {
        final tokens = FakeTokenStorage(initial: _tokens);
        final hold = Completer<http.Response>();
        final server = await logoutDuringRefresh(tester, tokens, hold);
        await _login(tester);
        expect(tokens.current, relogin);

        hold.complete(answer());
        await tester.pumpAndSettle();

        expect(tokens.current, relogin);
        expect(_noTeamScreen, findsOneWidget);
        expect(_loginScreen, findsNothing);
        expect(server.to('teams/join'), hasLength(1));
        expect(server.to('auth/logout'), hasLength(1));
      });
    });
  });
}
