import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/app.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/screens/auth_gate.dart';
import 'package:hymn_app/screens/login_screen.dart';
import 'package:hymn_app/screens/root_screen.dart';

import 'support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';

void main() {
  test('HymnApp() stays const-constructible with no arguments', () {
    const app = HymnApp();
    expect(app.tokenStorage, isNull);
    expect(app.apiClient, isNull);
    expect(app.prefetch, isNull);
  });

  testWidgets('HymnApp hands its injected storage to AuthGate (AC-1)',
      (tester) async {
    final requests = <http.Request>[];
    final storage = FakeTokenStorage();
    await tester.pumpWidget(
      HymnApp(
        tokenStorage: storage,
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
    expect(storage.readCount, greaterThan(0));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(requests, isEmpty);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).title, 'Hymn');
  });

  testWidgets('HymnApp hands its injected ApiClient and prefetch on (AC-3)',
      (tester) async {
    final requests = <http.Request>[];
    final prefetched = <String>[];
    await tester.pumpWidget(
      HymnApp(
        tokenStorage: FakeTokenStorage(
          initial: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
        ),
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
    expect(requests.map((r) => r.url), [Uri.parse('$_baseUrl/scores')]);
    expect(prefetched, ['https://x/a.png']);
  });
}
