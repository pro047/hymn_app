import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/team_api.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/team_summary.dart';
import 'package:hymn_app/screens/join_team_screen.dart';

import '../support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';

const _t2Json = <String, Object?>{
  'id': 't2',
  'name': '청년부',
  'church_id': 'c2',
  'church_name': '사랑교회',
  'role': 'leader',
};

http.Response _json(Object payload, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(payload)),
      status,
      headers: {'content-type': 'application/json'},
    );

TeamApi _api(List<http.Request> requests,
        Future<http.Response> Function(http.Request) handler) =>
    TeamApi(
      client: ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) {
          requests.add(request);
          return handler(request);
        }),
      ),
      tokenStorage: FakeTokenStorage(
        initial: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      ),
    );

class _FormHarness {
  _FormHarness(this.handler);

  final Future<http.Response> Function(http.Request) handler;
  final List<http.Request> requests = [];
  final List<TeamSummary> joined = [];
  int alreadyMember = 0;
  int unauthorized = 0;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JoinTeamForm(
            teamApi: _api(requests, handler),
            onJoined: joined.add,
            onAlreadyMember: () => alreadyMember++,
            onUnauthorized: () => unauthorized++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String code) async {
    await tester.enterText(find.byKey(JoinTeamForm.codeFieldKey), code);
    await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
    await tester.pumpAndSettle();
  }
}

Finder _error(String message) => find.descendant(
      of: find.byKey(JoinTeamForm.errorTextKey),
      matching: find.text(message),
      matchRoot: true,
    );

ButtonStyleButton _submitButton(WidgetTester tester) =>
    tester.widget<ButtonStyleButton>(
      find.descendant(
        of: find.byKey(JoinTeamForm.submitButtonKey),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        matchRoot: true,
      ),
    );

void main() {
  testWidgets('AC-14 the form shows a code field and a 합류 button',
      (tester) async {
    final h = _FormHarness((_) async => _json(_t2Json, 201));
    await h.pump(tester);

    expect(find.byKey(JoinTeamForm.codeFieldKey), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(JoinTeamForm.submitButtonKey),
        matching: find.text('합류'),
      ),
      findsOneWidget,
    );
    expect(h.requests, isEmpty);
  });

  // AC-14: one POST with the code as typed, Bearer and JSON.
  testWidgets('AC-14 합류 posts {"join_code":"abc123"} once with Bearer a',
      (tester) async {
    final h = _FormHarness((_) async => _json(_t2Json, 201));
    await h.pump(tester);

    await h.submit(tester, 'abc123');

    expect(h.requests, hasLength(1));
    final post = h.requests.single;
    expect(post.method, 'POST');
    expect(post.url, Uri.parse('$_baseUrl/teams/join'));
    expect(jsonDecode(post.body), {'join_code': 'abc123'});
    expect(post.headers['authorization'], 'Bearer a');
    expect(post.headers['content-type'], startsWith('application/json'));
  });

  testWidgets('AC-14 a second tap while the request runs sends nothing',
      (tester) async {
    final pending = Completer<http.Response>();
    final h = _FormHarness((_) => pending.future);
    await h.pump(tester);

    await tester.enterText(find.byKey(JoinTeamForm.codeFieldKey), 'abc123');
    await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
    await tester.pump();

    expect(h.requests, hasLength(1));
    expect(_submitButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(JoinTeamForm.submitButtonKey),
        warnIfMissed: false);
    await tester.pump();

    expect(h.requests, hasLength(1));

    pending.complete(_json(_t2Json, 201));
    await tester.pumpAndSettle();

    expect(h.requests, hasLength(1));
    expect(h.joined, hasLength(1));
  });

  // AC-14 (D:48 yes): empty or blank codes never reach the server.
  for (final code in ['', '   ']) {
    testWidgets('AC-14 code "$code" shows 초대 코드를 입력해 주세요, no request',
        (tester) async {
      final h = _FormHarness((_) async => _json(_t2Json, 201));
      await h.pump(tester);

      await h.submit(tester, code);

      expect(h.requests, isEmpty);
      expect(_error('초대 코드를 입력해 주세요'), findsOneWidget);
      expect(h.joined, isEmpty);
      expect(h.alreadyMember, 0);
    });
  }

  // AC-15: 201 hands the joined team up.
  testWidgets('AC-15 a 201 calls onJoined with the team', (tester) async {
    final h = _FormHarness((_) async => _json(_t2Json, 201));
    await h.pump(tester);

    await h.submit(tester, 'abc123');

    expect(h.joined, hasLength(1));
    expect(
      h.joined.single,
      const TeamSummary(
        id: 't2',
        name: '청년부',
        churchId: 'c2',
        churchName: '사랑교회',
        role: 'leader',
      ),
    );
    expect(h.alreadyMember, 0);
  });

  // AC-16: 409 is not a form error; it goes to onAlreadyMember.
  testWidgets('AC-16 a 409 calls onAlreadyMember, not onJoined',
      (tester) async {
    final h = _FormHarness(
        (_) async => _json({'detail': '이미 속한 팀입니다.'}, 409));
    await h.pump(tester);

    await h.submit(tester, 'abc123');

    expect(h.alreadyMember, 1);
    expect(h.joined, isEmpty);
  });

  // AC-17: every other failure shows its message in the form.
  final failures = <String, (Future<http.Response> Function(http.Request), String)>{
    '403': (
      (_) async => _json(
          {'detail': '초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.'}, 403),
      '초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.',
    ),
    '429': (
      (_) async => _json({'detail': '요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.'}, 429),
      '요청이 너무 많습니다. 잠시 후 다시 시도해 주세요.',
    ),
    '422': (
      (_) async => _json({
            'detail': [
              {'loc': ['body', 'join_code'], 'msg': 'too long', 'type': 'x'},
            ],
          }, 422),
      '이메일 또는 비밀번호를 확인해 주세요',
    ),
    '500': ((_) async => http.Response('boom', 500), '서버에 연결할 수 없습니다'),
    'ClientException': (
      (_) async => throw http.ClientException('offline'),
      '서버에 연결할 수 없습니다',
    ),
  };
  failures.forEach((name, failure) {
    final (handler, message) = failure;
    testWidgets('AC-17 $name shows "$message" and stays on the form',
        (tester) async {
      final h = _FormHarness(handler);
      await h.pump(tester);

      await h.submit(tester, 'abc123');

      expect(_error(message), findsOneWidget);
      expect(find.byKey(JoinTeamForm.codeFieldKey), findsOneWidget);
      expect(h.joined, isEmpty);
      expect(h.alreadyMember, 0);
      expect(h.unauthorized, 0);
      expect(h.requests, hasLength(1));
    });
  });

  // Changed by F-3 AC-7: the 401 case above used to show its detail.
  testWidgets('F-3 AC-7 a 401 with a rejected refresh calls onUnauthorized',
      (tester) async {
    final h = _FormHarness(
        (_) async => _json({'detail': '토큰이 만료되었습니다.'}, 401));
    await h.pump(tester);

    await h.submit(tester, 'abc123');

    expect(h.unauthorized, 1);
    expect(find.byKey(JoinTeamForm.errorTextKey), findsNothing);
    expect(h.joined, isEmpty);
    expect(h.alreadyMember, 0);
    expect(h.requests.map((r) => r.url.path),
        ['/api/teams/join', '/api/auth/refresh']);
  });

  testWidgets('F-3 AC-9 a 401 with a failed refresh shows the network message',
      (tester) async {
    final h = _FormHarness((request) async =>
        request.url.path == '/api/auth/refresh'
            ? http.Response('boom', 500)
            : _json({'detail': '토큰이 만료되었습니다.'}, 401));
    await h.pump(tester);

    await h.submit(tester, 'abc123');

    expect(_error('서버에 연결할 수 없습니다'), findsOneWidget);
    expect(h.unauthorized, 0);
    expect(h.requests, hasLength(2));
    expect(_submitButton(tester).onPressed, isNotNull);
  });

  testWidgets('AC-17 the button is enabled again after a failure',
      (tester) async {
    final h = _FormHarness((_) async => http.Response('boom', 500));
    await h.pump(tester);

    await h.submit(tester, 'abc123');
    expect(_submitButton(tester).onPressed, isNotNull);

    await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
    await tester.pumpAndSettle();

    expect(h.requests, hasLength(2));
  });

  group('JoinTeamScreen', () {
    Future<List<JoinOutcome?>> pumpScreen(
      WidgetTester tester,
      Future<http.Response> Function(http.Request) handler,
    ) async {
      final outcomes = <JoinOutcome?>[];
      final requests = <http.Request>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  outcomes.add(await Navigator.of(context).push<JoinOutcome>(
                    MaterialPageRoute(
                      builder: (_) =>
                          JoinTeamScreen(teamApi: _api(requests, handler)),
                    ),
                  ));
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return outcomes;
    }

    testWidgets('AC-15 a 201 pops JoinedTeam with the team', (tester) async {
      final outcomes = await pumpScreen(tester, (_) async => _json(_t2Json, 201));
      expect(find.byKey(JoinTeamForm.codeFieldKey), findsOneWidget);

      await tester.enterText(find.byKey(JoinTeamForm.codeFieldKey), 'abc123');
      await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(JoinTeamScreen), findsNothing);
      expect(outcomes, hasLength(1));
      expect(
        outcomes.single,
        isA<JoinedTeam>().having((o) => o.team.id, 'team.id', 't2'),
      );
    });

    testWidgets('AC-16 a 409 pops AlreadyMember', (tester) async {
      final outcomes = await pumpScreen(
          tester, (_) async => _json({'detail': '이미 속한 팀입니다.'}, 409));

      await tester.enterText(find.byKey(JoinTeamForm.codeFieldKey), 'abc123');
      await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(JoinTeamScreen), findsNothing);
      expect(outcomes, hasLength(1));
      expect(outcomes.single, isA<AlreadyMember>());
    });

    testWidgets('F-3 AC-7 a settled 401 pops JoinSessionEnded',
        (tester) async {
      final outcomes = await pumpScreen(
          tester, (_) async => _json({'detail': '토큰이 만료되었습니다.'}, 401));

      await tester.enterText(find.byKey(JoinTeamForm.codeFieldKey), 'abc123');
      await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(JoinTeamScreen), findsNothing);
      expect(outcomes, hasLength(1));
      expect(outcomes.single, isA<JoinSessionEnded>());
    });

    testWidgets('AC-17 a 403 keeps the screen open', (tester) async {
      final outcomes = await pumpScreen(
        tester,
        (_) async => _json(
            {'detail': '초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.'}, 403),
      );

      await tester.enterText(find.byKey(JoinTeamForm.codeFieldKey), 'wrong');
      await tester.tap(find.byKey(JoinTeamForm.submitButtonKey));
      await tester.pumpAndSettle();

      expect(find.byType(JoinTeamScreen), findsOneWidget);
      expect(outcomes, isEmpty);
      expect(_error('초대 코드가 올바르지 않습니다. 교회 리더에게 확인해 주세요.'),
          findsOneWidget);
    });
  });
}
