import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/app.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/team_summary.dart';
import 'package:hymn_app/screens/auth_gate.dart';
import 'package:hymn_app/screens/login_screen.dart';
import 'package:hymn_app/screens/root_screen.dart';

import 'support/fake_team_storage.dart';
import 'support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';
const _t1 = TeamSummary(
  id: 't1',
  name: '찬양팀',
  churchId: 'c1',
  churchName: '은혜교회',
  role: 'member',
);

void main() {
  test('HymnApp() stays const-constructible with no arguments', () {
    const app = HymnApp();
    expect(app.tokenStorage, isNull);
    expect(app.apiClient, isNull);
    expect(app.prefetch, isNull);
    expect(app.teamStorage, isNull);
  });

  testWidgets('HymnApp hands its injected storage to AuthGate (AC-1)',
      (tester) async {
    final requests = <http.Request>[];
    final storage = FakeTokenStorage();
    final teams = FakeTeamStorage();
    await tester.pumpWidget(
      HymnApp(
        tokenStorage: storage,
        teamStorage: teams,
        apiClient: ApiClient(
          baseUrl: _baseUrl,
          httpClient: MockClient((request) async {
            requests.add(request);
            return http.Response('[]', 200);
          }),
        ),
        prefetch: (_) async {},
      ),
    );
    await tester.pumpAndSettle();

    final gate = tester.widget<AuthGate>(find.byType(AuthGate));
    expect(identical(gate.tokenStorage, storage), isTrue);
    expect(identical(gate.teamStorage, teams), isTrue);
    expect(storage.readCount, greaterThan(0));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(requests, isEmpty);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).title, 'Hymn');
  });

  // AC-5: with a remembered team the list goes to the team path.
  testWidgets('AC-5 HymnApp hands its injected ApiClient and prefetch on (AC-3)',
      (tester) async {
    final requests = <http.Request>[];
    final prefetched = <String>[];
    await tester.pumpWidget(
      HymnApp(
        tokenStorage: FakeTokenStorage(
          initial: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
        ),
        teamStorage: FakeTeamStorage(initial: _t1),
        apiClient: ApiClient(
          baseUrl: _baseUrl,
          httpClient: MockClient((request) async {
            requests.add(request);
            return http.Response(
              jsonEncode([
                {'id': 's1', 'title': 'A', 'download_url': 'https://x/a.png'},
              ]),
              200,
            );
          }),
        ),
        prefetch: (urls) async => prefetched.addAll(urls),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RootScreen), findsOneWidget);
    expect(
      requests.map((r) => r.url),
      [Uri.parse('$_baseUrl/teams/t1/scores')],
    );
    expect(prefetched, ['https://x/a.png']);
  });
}
