import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/scores_api.dart';
import 'package:hymn_app/screens/root_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';

const _baseUrl = 'http://api.test/api';

class _Harness {
  _Harness(this.handler, {Future<void> Function()? onLogout})
      : _onLogout = onLogout;

  final Future<http.Response> Function(http.Request request) handler;
  final Future<void> Function()? _onLogout;
  final List<http.Request> requests = [];
  final List<List<String>> prefetched = [];
  int logouts = 0;
  int unauthorized = 0;

  Future<void> pump(WidgetTester tester) async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient((request) {
        requests.add(request);
        return handler(request);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: RootScreen(
          scoresApi: ScoresApi(client: client),
          onLogout: () async {
            logouts++;
            if (_onLogout != null) await _onLogout();
          },
          onUnauthorized: () => unauthorized++,
          prefetch: (urls) async => prefetched.add(urls.toList()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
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

void main() {
  // AC-9: a non-401 failure keeps the existing error screen and retry.
  testWidgets('AC-9 500 shows the error screen; 다시 시도 requests again',
      (tester) async {
    final h = _Harness((_) async => http.Response('boom', 500));
    await h.pump(tester);

    expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(h.unauthorized, 0);
    expect(h.requests, hasLength(1));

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

    await tester.tap(find.byKey(RootScreen.logoutButtonKey));
    await tester.pump();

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
}
