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
import 'package:hymn_app/screens/auth_gate.dart';
import 'package:hymn_app/screens/login_screen.dart';
import 'package:hymn_app/screens/root_screen.dart';

import '../support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';
const _tokens = AuthTokens(accessToken: 'a', refreshToken: 'r');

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

/// Fake server: routes by path and records every request.
class _Server {
  _Server({_Handler? scores, _Handler? login, _Handler? logout})
      : scores = scores ?? ((_) async => _json([])),
        login = login ?? ((_) async => _loginOk()),
        logout = logout ?? ((_) async => http.Response('', 204));

  final _Handler scores;
  final _Handler login;
  final _Handler logout;
  final List<http.Request> requests = [];

  List<http.Request> to(String path) =>
      requests.where((r) => r.url.path == '/api/$path').toList();

  ApiClient client() => ApiClient(
        baseUrl: _baseUrl,
        httpClient: MockClient((request) {
          requests.add(request);
          switch (request.url.path) {
            case '/api/scores':
              return scores(request);
            case '/api/auth/login':
              return login(request);
            case '/api/auth/logout':
              return logout(request);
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
}) async {
  await tester.pumpWidget(
    HymnApp(
      key: key,
      tokenStorage: storage,
      apiClient: server.client(),
      prefetch: _noPrefetch,
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _loginScreen => find.byType(LoginScreen);
Finder get _rootScreen => find.byType(RootScreen);

Future<void> _tapLogout(WidgetTester tester) async {
  await tester.tap(find.byKey(RootScreen.logoutButtonKey));
  await tester.pumpAndSettle();
}

void _expectLoggedOut(FakeTokenStorage storage) {
  expect(storage.current, isNull);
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

  // AC-2: login -> list, with the stored access token on /scores.
  testWidgets('AC-2 logging in opens the list and requests /scores',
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
    expect(server.to('scores'), hasLength(1));
    expect(server.to('scores').single.headers['authorization'], 'Bearer a');
  });

  // AC-3: stored token -> straight to the list.
  testWidgets('AC-3 stored tokens skip the login screen', (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server();

    await _pumpApp(tester, storage, server);

    expect(_loginScreen, findsNothing);
    expect(_rootScreen, findsOneWidget);
    expect(server.to('scores'), hasLength(1));
    expect(server.to('scores').single.headers['authorization'], 'Bearer a');
    expect(server.to('auth/login'), isEmpty);
  });

  // AC-8 (D:407 yes): 401 on the list -> server logout, tokens wiped, login.
  testWidgets('AC-8 /scores 401 logs out on the server and shows login',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server(
      scores: (_) async => _json({'detail': 'token expired'}, 401),
    );

    await _pumpApp(tester, storage, server);

    _expectLoggedOut(storage);
    expect(server.to('auth/logout'), hasLength(1));
    expect(
      jsonDecode(server.to('auth/logout').single.body),
      {'refresh_token': 'r'},
    );
    expect(server.to('scores'), hasLength(1));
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

  // AC-9: other failures keep the user logged in on the error screen.
  testWidgets('AC-9 /scores 500 keeps the tokens and shows the error screen',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server(scores: (_) async => http.Response('boom', 500));

    await _pumpApp(tester, storage, server);

    expect(find.text('악보를 불러오지 못했어요'), findsOneWidget);
    expect(_loginScreen, findsNothing);
    expect(storage.current, _tokens);
    expect(server.to('auth/logout'), isEmpty);
  });

  // AC-15: the logout button revokes on the server and wipes the device.
  testWidgets('AC-15 logout posts the refresh token, wipes, shows login',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server();
    await _pumpApp(tester, storage, server);
    expect(_rootScreen, findsOneWidget);

    await _tapLogout(tester);

    _expectLoggedOut(storage);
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

    await tester.tap(find.byKey(RootScreen.logoutButtonKey));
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

  // AC-16: after logout, a restart starts at the login screen.
  testWidgets('AC-16 restart after logout shows login with no /scores',
      (tester) async {
    final storage = FakeTokenStorage(initial: _tokens);
    final server = _Server();
    await _pumpApp(tester, storage, server, key: const ValueKey('first'));
    await _tapLogout(tester);
    final scoresBefore = server.to('scores').length;

    await _pumpApp(tester, storage, server, key: const ValueKey('restart'));

    _expectLoggedOut(storage);
    expect(server.to('scores'), hasLength(scoresBefore));
  });

  testWidgets('logging in again after logout reloads the list',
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
    expect(server.to('scores'), hasLength(2));
    expect(storage.current, _tokens);
  });
}
