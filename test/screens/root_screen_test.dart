import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/scores_api.dart';
import 'package:hymn_app/data/team_api.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/team_summary.dart';
import 'package:hymn_app/screens/join_team_screen.dart';
import 'package:hymn_app/screens/root_screen.dart';
import 'package:hymn_app/screens/score_pager_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/team_selector.dart';

import '../support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';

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
const _t1 = TeamSummary(
  id: 't1',
  name: '찬양팀',
  churchId: 'c1',
  churchName: '은혜교회',
  role: 'member',
);

class _Harness {
  _Harness(
    this.handler, {
    Future<void> Function()? onLogout,
    this.team = _t1,
    this.now = DateTime.now,
  }) : _onLogout = onLogout;

  final Future<http.Response> Function(http.Request request) handler;
  final Future<void> Function()? _onLogout;
  final TeamSummary team;
  final DateTime Function() now;
  final List<http.Request> requests = [];
  final List<List<String>> prefetched = [];
  final List<TeamSummary> selected = [];
  final List<TeamSummary> joined = [];
  int logouts = 0;
  int unauthorized = 0;
  int teamGone = 0;
  int alreadyMember = 0;

  List<http.Request> to(String path) =>
      requests.where((r) => r.url.path == '/api/$path').toList();

  Future<void> pump(WidgetTester tester) async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient((request) {
        requests.add(request);
        return handler(request);
      }),
    );
    final tokens = FakeTokenStorage(
      initial: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: RootScreen(
          scoresApi: ScoresApi(client: client, tokenStorage: tokens),
          team: team,
          teamApi: TeamApi(client: client, tokenStorage: tokens),
          onLogout: () async {
            logouts++;
            if (_onLogout != null) await _onLogout();
          },
          onUnauthorized: () => unauthorized++,
          onTeamGone: () => teamGone++,
          onTeamSelected: selected.add,
          onJoined: joined.add,
          onAlreadyMember: () => alreadyMember++,
          prefetch: (urls) async => prefetched.add(urls.toList()),
          now: now,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

/// Routes /api/teams, /api/teams/join and /api/auth/refresh (rejected unless
/// [refresh] is given); everything else gets [scores].
Future<http.Response> Function(http.Request) _routes({
  Future<http.Response> Function(http.Request)? scores,
  Future<http.Response> Function(http.Request)? teams,
  Future<http.Response> Function(http.Request)? join,
  Future<http.Response> Function(http.Request)? refresh,
}) {
  return (request) {
    switch (request.url.path) {
      case '/api/teams':
        return (teams ?? (_) async => _json([_t1Json, _t2Json]))(request);
      case '/api/teams/join':
        return (join ?? (_) async => _json(_t2Json, 201))(request);
      case '/api/auth/refresh':
        return (refresh ??
            (_) async => _json({'detail': 'rejected'}, 401))(request);
    }
    return (scores ?? (_) async => _json([]))(request);
  };
}

/// The home title; with no songs it is the upcoming Sunday.
Finder _homeTitle() => find.textContaining(RegExp(r'^\d+월 \d+일\(일\)$'));

Future<void> _openSelector(WidgetTester tester) async {
  await tester.tap(find.byKey(TeamSelector.buttonKey));
  await tester.pumpAndSettle();
}

Future<void> _openJoin(WidgetTester tester, String code) async {
  await _openSelector(tester);
  await tester.tap(find.byKey(TeamSelector.joinOptionKey));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(JoinTeamForm.codeFieldKey), code);
  await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
  await tester.pumpAndSettle();
}

http.Response _json(Object payload, [int status = 200]) => http.Response(
      jsonEncode(payload),
      status,
      headers: {'content-type': 'application/json'},
    );

IconButton _logoutButton(WidgetTester tester) => tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(RootScreen.logoutButtonKey),
        matching: find.byType(IconButton),
        matchRoot: true,
      ),
    );

/// Taps [button] and confirms the dialog.
Future<void> _logoutWith(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, '로그아웃'));
  await tester.pump();
}

const _refreshFailed = '새로고침하지 못했어요';

Future<void> _pull(WidgetTester tester) async {
  await tester.fling(find.byType(ListView), const Offset(0, 400), 1500);
  await tester.pumpAndSettle();
}

Future<void> _resume(WidgetTester tester) async {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

/// Fails every image and records the urls it was asked for.
class _FailingImages implements BaseCacheManager {
  final List<String> urls = [];

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    urls.add(url);
    return Stream.error(Exception('403'));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // AC-5 (F-1 AC-9): a non-401 failure keeps the error screen and retry,
  // now on the team path.
  testWidgets('AC-5 AC-9 500 shows the error screen; 다시 시도 requests again',
      (tester) async {
    final h = _Harness((_) async => http.Response('boom', 500));
    await h.pump(tester);

    expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(h.unauthorized, 0);
    expect(h.teamGone, 0);
    expect(h.requests, hasLength(1));
    expect(h.requests.single.url, Uri.parse('$_baseUrl/teams/t1/scores'));

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(h.requests, hasLength(2));
    expect(h.unauthorized, 0);
  });

  // AC-8: a 401 hands control back to the gate.
  testWidgets('AC-8 401 calls onUnauthorized once', (tester) async {
    final h = _Harness((_) async => _json({'detail': 'expired'}, 401));
    await h.pump(tester);

    expect(h.unauthorized, 1);
    expect(h.logouts, 0);
    expect(h.teamGone, 0);
  });

  // AC-13: only non-blank http(s) rows are prefetched.
  testWidgets('AC-13 prefetch gets the non-blank http urls only',
      (tester) async {
    final h = _Harness(
      (_) async => _json([
        {'id': 's1', 'title': 'A', 'download_url': 'https://x/a.png'},
        {'id': 's2', 'title': 'Blank', 'download_url': null, 'file_url': null},
        {'id': 's3', 'title': 'C', 'file_url': 'https://x/c.png'},
        {'id': 's4', 'title': 'D', 'download_url': 'scores/d.png'},
        {'id': 's5', 'title': 'E', 'download_url': '', 'file_url': ''},
      ]),
    );
    await h.pump(tester);

    expect(h.prefetched, hasLength(1));
    expect(h.prefetched.single, ['https://x/a.png', 'https://x/c.png']);
  });

  testWidgets('AC-13 an all-blank list prefetches nothing', (tester) async {
    final h = _Harness(
      (_) async => _json([
        {'id': 's1', 'title': 'Blank'},
        {'id': 's2', 'title': 'Empty', 'download_url': '', 'file_url': ''},
      ]),
    );
    await h.pump(tester);

    expect(h.prefetched.expand((urls) => urls), isEmpty);
  });

  // AC-15: logout button on the list screen, no double request.
  testWidgets('AC-15 the list shows a 로그아웃 button', (tester) async {
    final h = _Harness((_) async => _json([]));
    await h.pump(tester);

    expect(find.byKey(RootScreen.logoutButtonKey), findsOneWidget);
    expect(find.byTooltip('로그아웃'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(RootScreen.logoutButtonKey),
        matching: find.byIcon(Icons.logout_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('AC-15 double tap while logging out calls onLogout once',
      (tester) async {
    final pending = Completer<void>();
    final h = _Harness((_) async => _json([]), onLogout: () => pending.future);
    await h.pump(tester);

    await _logoutWith(tester, find.byKey(RootScreen.logoutButtonKey));

    expect(h.logouts, 1);
    expect(_logoutButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(RootScreen.logoutButtonKey),
        warnIfMissed: false);
    await tester.pump();

    expect(h.logouts, 1);

    pending.complete();
    await tester.pumpAndSettle();

    expect(_logoutButton(tester).onPressed, isNotNull);
  });

  // AC-9: a 404 on the remembered team hands control back to the gate.
  testWidgets('AC-9 404 calls onTeamGone once, not onUnauthorized',
      (tester) async {
    final h = _Harness(
      (_) async => _json({'detail': '팀을 찾을 수 없습니다.'}, 404),
    );
    await h.pump(tester);

    expect(h.teamGone, 1);
    expect(h.unauthorized, 0);
    expect(h.logouts, 0);
  });

  // AC-11: the current team is shown on the list screen.
  testWidgets('AC-11 the list shows a team selector with the current team',
      (tester) async {
    final h = _Harness(_routes());
    await h.pump(tester);

    expect(find.byKey(TeamSelector.buttonKey), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(TeamSelector.buttonKey),
        matching: find.text('은혜교회 · 찬양팀'),
      ),
      findsOneWidget,
    );
    // Opening the list alone does not ask for the teams.
    expect(h.to('teams'), isEmpty);
  });

  // AC-12: tapping the selector loads every team plus the join entry.
  testWidgets('AC-12 the selector sheet lists my teams and 코드로 팀 합류',
      (tester) async {
    final h = _Harness(_routes());
    await h.pump(tester);

    await _openSelector(tester);

    expect(h.to('teams'), hasLength(1));
    expect(h.to('teams').single.method, 'GET');
    expect(h.to('teams').single.headers['authorization'], 'Bearer a');
    expect(find.byKey(TeamSelector.optionKey('t1')), findsOneWidget);
    expect(find.byKey(TeamSelector.optionKey('t2')), findsOneWidget);
    expect(find.byKey(TeamSelector.joinOptionKey), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(TeamSelector.joinOptionKey),
        matching: find.text('코드로 팀 합류'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(TeamSelector.optionKey('t2')),
        matching: find.text('청년부'),
      ),
      findsOneWidget,
    );
    expect(find.text('사랑교회'), findsOneWidget);
  });

  testWidgets('AC-12 a 401 in the sheet closes it and calls onUnauthorized',
      (tester) async {
    final h = _Harness(
      _routes(teams: (_) async => _json({'detail': 'expired'}, 401)),
    );
    await h.pump(tester);

    await _openSelector(tester);

    expect(h.unauthorized, 1);
    expect(h.to('auth/refresh'), hasLength(1));
    expect(find.byKey(TeamSelector.joinOptionKey), findsNothing);
  });

  testWidgets('AC-12 a 500 in the sheet shows the error and 다시 시도 refetches',
      (tester) async {
    final h = _Harness(_routes(teams: (_) async => http.Response('boom', 500)));
    await h.pump(tester);

    await _openSelector(tester);

    expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(h.unauthorized, 0);
    expect(h.to('teams'), hasLength(1));

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(h.to('teams'), hasLength(2));
  });

  // AC-13: picking another team reports it; picking the same one does not.
  testWidgets('AC-13 picking another team closes the sheet and reports it',
      (tester) async {
    final h = _Harness(_routes());
    await h.pump(tester);
    await _openSelector(tester);

    await tester.tap(find.byKey(TeamSelector.optionKey('t2')));
    await tester.pumpAndSettle();

    expect(h.selected.map((t) => t.id), ['t2']);
    expect(h.selected.single.churchName, '사랑교회');
    expect(find.byKey(TeamSelector.optionKey('t2')), findsNothing);
  });

  testWidgets('AC-13 picking the current team only closes the sheet',
      (tester) async {
    final h = _Harness(_routes());
    await h.pump(tester);
    final scoresBefore = h.to('teams/t1/scores').length;
    await _openSelector(tester);

    await tester.tap(find.byKey(TeamSelector.optionKey('t1')));
    await tester.pumpAndSettle();

    expect(h.selected, isEmpty);
    expect(find.byKey(TeamSelector.optionKey('t1')), findsNothing);
    expect(h.to('teams/t1/scores'), hasLength(scoresBefore));
  });

  // AC-14: 코드로 팀 합류 opens the join screen.
  testWidgets('AC-14 the join entry opens JoinTeamScreen with a code field',
      (tester) async {
    final h = _Harness(_routes());
    await h.pump(tester);
    await _openSelector(tester);

    await tester.tap(find.byKey(TeamSelector.joinOptionKey));
    await tester.pumpAndSettle();

    expect(find.byType(JoinTeamScreen), findsOneWidget);
    expect(find.byKey(JoinTeamForm.codeFieldKey), findsOneWidget);
    expect(h.to('teams/join'), isEmpty);
  });

  // AC-15: a successful join closes the screen and reports the team.
  testWidgets('AC-15 a 201 closes JoinTeamScreen and calls onJoined',
      (tester) async {
    final h = _Harness(_routes());
    await h.pump(tester);

    await _openJoin(tester, 'abc123');

    expect(h.to('teams/join'), hasLength(1));
    expect(find.byType(JoinTeamScreen), findsNothing);
    expect(h.joined.map((t) => t.id), ['t2']);
    expect(h.alreadyMember, 0);
  });

  // AC-16: 409 closes the screen and hands over to the gate.
  testWidgets('AC-16 a 409 closes JoinTeamScreen and calls onAlreadyMember',
      (tester) async {
    final h = _Harness(_routes(
      join: (_) async => _json({'detail': '이미 속한 팀입니다.'}, 409),
    ));
    await h.pump(tester);

    await _openJoin(tester, 'abc123');

    expect(h.alreadyMember, 1);
    expect(h.joined, isEmpty);
    expect(find.byType(JoinTeamScreen), findsNothing);
  });

  // AC-17: other failures stay on the join screen.
  testWidgets('AC-17 a 403 keeps JoinTeamScreen open with the detail',
      (tester) async {
    final h = _Harness(_routes(
      join: (_) async => _json(
          {'detail': '초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.'}, 403),
    ));
    await h.pump(tester);

    await _openJoin(tester, 'wrong');

    expect(find.byType(JoinTeamScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(JoinTeamForm.errorTextKey),
        matching: find.text('초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.'),
        matchRoot: true,
      ),
      findsOneWidget,
    );
    expect(h.joined, isEmpty);
    expect(h.alreadyMember, 0);
    expect(h.unauthorized, 0);
  });

  testWidgets('F-3 AC-7 a settled join 401 closes the screen and reports it',
      (tester) async {
    final h = _Harness(
      _routes(join: (_) async => _json({'detail': 'expired'}, 401)),
    );
    await h.pump(tester);

    await _openJoin(tester, 'abc123');

    expect(find.byType(JoinTeamScreen), findsNothing);
    expect(h.unauthorized, 1);
    expect(h.joined, isEmpty);
    expect(h.alreadyMember, 0);
  });

  testWidgets('F-3 AC-9 an unsettled join 401 stays with the network message',
      (tester) async {
    final h = _Harness(_routes(
      join: (_) async => _json({'detail': 'expired'}, 401),
      refresh: (_) async => http.Response('boom', 500),
    ));
    await h.pump(tester);

    await _openJoin(tester, 'abc123');

    expect(find.byType(JoinTeamScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(JoinTeamForm.errorTextKey),
        matching: find.text('서버에 연결할 수 없습니다'),
        matchRoot: true,
      ),
      findsOneWidget,
    );
    expect(h.unauthorized, 0);
  });

  // A 404 from the refresh itself must not read as "this team is gone".
  for (final status in [500, 404]) {
    testWidgets('F-3 AC-9 a list 401 with refresh $status shows the error only',
        (tester) async {
      final h = _Harness(_routes(
        scores: (_) async => _json({'detail': 'expired'}, 401),
        refresh: (_) async => http.Response('no', status),
      ));
      await h.pump(tester);

      expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
      expect(h.unauthorized, 0);
      expect(h.teamGone, 0);
      expect(h.to('auth/refresh'), hasLength(1));
    });
  }

  testWidgets('F-3 AC-9 AC-10 a sheet 401 with refresh 500 can be retried',
      (tester) async {
    var refreshStatus = 500;
    final h = _Harness(_routes(
      teams: (request) async =>
          request.headers['authorization'] == 'Bearer a2'
              ? _json([_t1Json, _t2Json])
              : _json({'detail': 'expired'}, 401),
      refresh: (_) async => _json(
          {'access_token': 'a2', 'refresh_token': 'r2'}, refreshStatus),
    ));
    await h.pump(tester);

    await _openSelector(tester);

    expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
    expect(h.unauthorized, 0);

    refreshStatus = 200;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();

    expect(find.byKey(TeamSelector.optionKey('t2')), findsOneWidget);
    expect(h.unauthorized, 0);
  });

  void expectNavItem(WidgetTester tester, IconData icon, {required bool on}) {
    const accentInk = Color(0xFF4A54B0);
    const muted = Color(0xFF6C6C75);
    expect(tester.widget<Icon>(find.byIcon(icon)).color, on ? accentInk : muted);
    final box = find
        .ancestor(of: find.byIcon(icon), matching: find.byType(Container))
        .first;
    final decoration =
        tester.widget<Container>(box).decoration! as BoxDecoration;
    expect(decoration.color, on ? const Color(0x175E6AD2) : isNull);
    expect(decoration.borderRadius, BorderRadius.circular(6));
    expect(decoration.border, isNull);
    expect(tester.getSize(box), const Size(64, 44));
  }

  testWidgets('F-4 AC-7 the bottom bar marks only the selected tab',
      (tester) async {
    final h = _Harness(_routes());
    await h.pump(tester);

    expectNavItem(tester, Icons.auto_awesome_mosaic_rounded, on: true);
    expectNavItem(tester, Icons.queue_music_rounded, on: false);
    expect(_logoutButton(tester).color, const Color(0xFF6C6C75));

    final bar = tester.widget<Container>(
      find
          .ancestor(
            of: find.byKey(RootScreen.logoutButtonKey),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(
      (bar.decoration! as BoxDecoration).border,
      const Border(top: BorderSide(color: Color(0x14000000))),
    );

    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pumpAndSettle();

    expectNavItem(tester, Icons.auto_awesome_mosaic_rounded, on: false);
    expectNavItem(tester, Icons.queue_music_rounded, on: true);
  });

  testWidgets('F-6 AC-11 the bottom bar is 56 high plus the device inset',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final h = _Harness(_routes());
    await h.pump(tester);
    final bar = find
        .ancestor(
          of: find.byKey(RootScreen.logoutButtonKey),
          matching: find.byType(Container),
        )
        .first;
    expect(tester.getSize(bar).height, 56);

    tester.view.padding = const FakeViewPadding(bottom: 34);
    await tester.pumpAndSettle();
    expect(tester.getSize(bar).height, 90);
    expect(tester.takeException(), isNull);
  });

  // A RenderFlex overflow is reported as an exception.
  testWidgets('F-4 AC-9 both tabs fit a 360 wide screen', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final h = _Harness(_routes());
    await h.pump(tester);
    expect(_homeTitle(), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pumpAndSettle();
    expect(find.text('콘티'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('F-7 team bar', () {
    final button = find.byKey(TeamSelector.buttonKey);
    final arrow = find.byIcon(Icons.expand_more_rounded);
    Finder label() =>
        find.descendant(of: button, matching: find.byType(Text));
    // The nearest Material, which is also the one the press effect paints on.
    Finder bar() =>
        find.ancestor(of: button, matching: find.byType(Material)).first;

    void setView(WidgetTester tester, {FakeViewPadding? padding}) {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      if (padding != null) tester.view.padding = padding;
      addTearDown(tester.view.reset);
    }

    void expectBar(WidgetTester tester, {required double inset}) {
      expect(tester.getRect(bar()), Rect.fromLTWH(0, 0, 360, inset + 48));
      expect(tester.getRect(button), Rect.fromLTWH(0, inset, 360, 48));
      final material = tester.widget<Material>(bar());
      expect(material.color, const Color(0xFFFFFFFF));
      expect(material.elevation, 0);
      expect(material.borderRadius, isNull);
      expect(
        material.shape,
        const Border(bottom: BorderSide(color: Color(0x14000000), width: 1)),
      );
      final text = tester.getRect(label());
      expect(text.left, 20);
      expect(text.top, greaterThanOrEqualTo(inset));
      // Centered in the 47 above the line.
      expect(text.center.dy, closeTo(inset + 23.5, 0.51));
      expect(tester.getRect(arrow).center.dy, closeTo(inset + 23.5, 0.51));
    }

    for (final inset in [0.0, 24.0]) {
      testWidgets('AC-1 AC-2 both tabs show the bar with a top inset of $inset',
          (tester) async {
        setView(tester, padding: FakeViewPadding(top: inset));
        await _Harness(_routes()).pump(tester);

        expectBar(tester, inset: inset);
        // The inset is not applied a second time to the tab body.
        expect(tester.getRect(_homeTitle()).top, inset + 48 + 20);

        await tester.tap(find.byIcon(Icons.queue_music_rounded));
        await tester.pumpAndSettle();

        expectBar(tester, inset: inset);
        expect(tester.getRect(find.text('콘티')).top, inset + 48 + 20);
      });
    }

    testWidgets('the tab body still reaches the bottom bar with a bottom inset',
        (tester) async {
      setView(tester, padding: const FakeViewPadding(top: 24, bottom: 34));
      await _Harness(_routes()).pump(tester);

      expect(
        tester.getRect(find.byType(ListView)),
        const Rect.fromLTRB(0, 24 + 48, 360, 800 - 56 - 34),
      );
    });

    testWidgets('AC-3 FR-3 a muted 20 arrow sits 4 after the name',
        (tester) async {
      setView(tester);
      await _Harness(_routes()).pump(tester);

      final icon = tester.widget<Icon>(arrow);
      expect(icon.size, 20);
      expect(icon.color, const Color(0xFF6C6C75));
      expect(tester.getSize(arrow), const Size(20, 20));
      expect(
        tester.getRect(arrow).left - tester.getRect(label()).right,
        closeTo(4, 0.01),
      );
      final style = tester.widget<Text>(label()).style!;
      expect(style.fontSize, 15);
      expect(style.fontWeight, FontWeight.w500);
      expect(style.color, const Color(0xFF1A1A1E));
    });

    testWidgets('AC-4 a long name is cut to one line at 360', (tester) async {
      setView(tester);
      await _Harness(_routes()).pump(tester);
      final oneLine = tester.getSize(label()).height;

      await tester.pumpWidget(const SizedBox());
      await _Harness(
        _routes(),
        team: TeamSummary(
          id: 't1',
          name: '아주 긴 찬양팀 이름 ' * 8,
          churchId: 'c1',
          churchName: '은혜교회',
          role: 'member',
        ),
      ).pump(tester);

      expect(tester.takeException(), isNull);
      expect(tester.getSize(label()).height, oneLine);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: label(), matching: find.byType(RichText)),
      );
      expect(paragraph.overflow, TextOverflow.ellipsis);
      expect(paragraph.didExceedMaxLines, isTrue);
      expect(tester.getRect(arrow).right, inInclusiveRange(300, 340));
      expect(tester.getRect(button).height, 48);
    });

    testWidgets('AC-5 the empty right end opens the sheet', (tester) async {
      setView(tester);
      await _Harness(_routes()).pump(tester);
      expect(tester.getRect(arrow).right, lessThan(350));

      await tester.tapAt(const Offset(358, 24));
      await tester.pumpAndSettle();

      expect(find.byKey(TeamSelector.joinOptionKey), findsOneWidget);
    });

    testWidgets('FR-6 nothing opaque covers the press effect', (tester) async {
      setView(tester);
      await _Harness(_routes()).pump(tester);

      for (final type in [DecoratedBox, ColoredBox, Material]) {
        expect(
          find.descendant(of: bar(), matching: find.byType(type)),
          findsNothing,
          reason: '$type',
        );
      }
    });
  });

  group('refresh', () {
    final now = DateTime(2026, 12, 23);
    http.Response songs() => _json([
          {'id': 's1', 'title': 'sunday', 'date': '2026-12-27'},
          {'id': 's2', 'title': 'january', 'date': '2027-01-10'},
        ]);

    testWidgets('A1 the list stays while refreshing and after a failure',
        (tester) async {
      var answer = Future.value(songs());
      final h = _Harness((_) => answer, now: () => now);
      await h.pump(tester);

      final pending = Completer<http.Response>();
      answer = pending.future;
      await tester.fling(find.byType(ListView), const Offset(0, 400), 1500);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(h.requests, hasLength(2));
      expect(find.text('sunday'), findsOneWidget);

      pending.complete(http.Response('boom', 500));
      await tester.pumpAndSettle();

      expect(find.text('sunday'), findsOneWidget);
      expect(find.text(_refreshFailed), findsOneWidget);
      expect(find.text('악보를 불러오지 못했어요'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('A1 a refresh keeps the month and the week, then shows new songs',
        (tester) async {
      var status = 200;
      var body = songs();
      final h = _Harness(
        (_) async => status == 200 ? body : http.Response('boom', status),
        now: () => now,
      );
      await h.pump(tester);
      await tester.tap(find.byIcon(Icons.queue_music_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('다음 달'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2주차'));
      await tester.pumpAndSettle();
      expect(find.text('january'), findsOneWidget);

      status = 500;
      await _pull(tester);
      expect(h.requests, hasLength(2));
      expect(find.text('2027년 1월'), findsOneWidget);
      expect(find.text('january'), findsOneWidget);

      status = 200;
      body = _json([
        {'id': 's3', 'title': 'new song', 'date': '2027-01-10'},
      ]);
      await _pull(tester);
      expect(find.text('2027년 1월'), findsOneWidget);
      expect(find.text('new song'), findsOneWidget);
    });

    testWidgets('A1 switching tabs keeps the chosen month and week',
        (tester) async {
      await _Harness((_) async => songs(), now: () => now).pump(tester);
      await tester.tap(find.byIcon(Icons.queue_music_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('다음 달'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2주차'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.auto_awesome_mosaic_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.queue_music_rounded));
      await tester.pumpAndSettle();

      expect(find.text('2027년 1월'), findsOneWidget);
      expect(find.text('january'), findsOneWidget);
    });

    for (final (status, unauthorized, gone) in [(401, 1, 0), (404, 0, 1)]) {
      testWidgets('A1 a refresh $status is handed over without a message',
          (tester) async {
        var answer = songs();
        final h = _Harness(_routes(scores: (_) async => answer));
        await h.pump(tester);

        answer = _json({'detail': 'no'}, status);
        await _pull(tester);

        expect(h.unauthorized, unauthorized);
        expect(h.teamGone, gone);
        expect(find.text(_refreshFailed), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('A5 coming back after 10 minutes refreshes quietly',
        (tester) async {
      var clock = now;
      var answer = songs();
      final h = _Harness((_) async => answer, now: () => clock);
      await h.pump(tester);

      clock = now.add(const Duration(minutes: 9, seconds: 59));
      await _resume(tester);
      expect(h.requests, hasLength(1));

      clock = now.add(const Duration(minutes: 10));
      answer = http.Response('boom', 500);
      await _resume(tester);
      expect(h.requests, hasLength(2));
      expect(find.text('sunday'), findsOneWidget);
      expect(find.text(_refreshFailed), findsNothing);

      // The failure did not count, so the next return tries again.
      answer = _json([
        {'id': 's3', 'title': 'new song', 'date': '2026-12-27'},
      ]);
      await _resume(tester);
      expect(h.requests, hasLength(3));
      expect(find.text('new song'), findsOneWidget);

      await _resume(tester);
      expect(h.requests, hasLength(3));
    });

    group('A8 다시 시도 on a score', () {
      late _FailingImages images;
      // Not restored: reading the original would open the real cache.
      setUp(() => CachedNetworkImageProvider.defaultCacheManager =
          images = _FailingImages());

      http.Response signed(String signature) => _json([
            {
              'id': 's1',
              'title': 'sunday',
              'date': '2026-12-27',
              'download_url': 'https://s3.test/a.png?sig=$signature',
            },
          ]);

      Future<void> tapRetry(WidgetTester tester) async {
        await tester.tap(find.text('다시 시도'));
        // The double tap recognizer above holds the tap for a moment.
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
      }

      testWidgets('draws again with the new signed url', (tester) async {
        var answer = signed('old');
        final h = _Harness((_) async => answer, now: () => now);
        await h.pump(tester);
        await tester.tap(find.text('sunday'));
        await tester.pumpAndSettle();
        expect(images.urls, everyElement(endsWith('sig=old')));

        answer = signed('new');
        images.urls.clear();
        await tapRetry(tester);

        expect(h.requests, hasLength(2));
        // Once on the open score, once on the row below it.
        expect(images.urls, contains('https://s3.test/a.png?sig=new'));
        expect(find.byType(ScorePagerScreen), findsOneWidget);
        expect(find.text('다시 시도'), findsOneWidget);
      });

      testWidgets('a 401 closes the score and hands over', (tester) async {
        var answer = signed('old');
        final h = _Harness(_routes(scores: (_) async => answer),
            now: () => now);
        await h.pump(tester);
        await tester.tap(find.text('sunday'));
        await tester.pumpAndSettle();

        answer = _json({'detail': 'expired'}, 401);
        await tapRetry(tester);

        expect(h.unauthorized, 1);
        expect(find.byType(ScorePagerScreen), findsNothing);
      });
    });
  });

  testWidgets('A9 logout asks first; 취소 keeps the session', (tester) async {
    final h = _Harness(_routes());
    await h.pump(tester);

    await tester.tap(find.byKey(RootScreen.logoutButtonKey));
    await tester.pumpAndSettle();
    expect(h.logouts, 0);
    await tester.tap(find.widgetWithText(TextButton, '취소'));
    await tester.pumpAndSettle();
    expect(h.logouts, 0);
    expect(_logoutButton(tester).onPressed, isNotNull);

    await _logoutWith(tester, find.byKey(RootScreen.logoutButtonKey));
    expect(h.logouts, 1);
  });

  testWidgets('A9 the load error screen can log out', (tester) async {
    final h = _Harness((_) async => http.Response('boom', 500));
    await h.pump(tester);

    await _logoutWith(tester, find.widgetWithText(TextButton, '로그아웃'));
    expect(h.logouts, 1);
  });

  testWidgets('A10 the tabs have a name and a selected state', (tester) async {
    final semantics = tester.ensureSemantics();
    await _Harness(_routes()).pump(tester);

    void expectTabs({required bool home}) {
      for (final (label, on) in [('홈', home), ('콘티', !home)]) {
        expect(
          tester.getSemantics(
            find.byIcon(label == '홈'
                ? Icons.auto_awesome_mosaic_rounded
                : Icons.queue_music_rounded),
          ),
          isSemantics(
              label: label, isButton: true, isSelected: on, hasTapAction: true),
        );
      }
    }

    expectTabs(home: true);
    expect(find.text('홈'), findsNothing);
    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pumpAndSettle();
    expectTabs(home: false);
    semantics.dispose();
  });
}
