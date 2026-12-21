import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/auth_api.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/screens/login_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';

import '../support/fake_token_storage.dart';

const _baseUrl = 'http://api.test/api';
const _tokens = AuthTokens(accessToken: 'a', refreshToken: 'r');

http.Response _loginOk() => http.Response(
      jsonEncode({
        'tokens': {
          'access_token': 'a',
          'refresh_token': 'r',
          'expires_in': 900,
        },
        'user': {'id': 'u1', 'email': 'manual@test.com'},
      }),
      200,
      headers: {'content-type': 'application/json'},
    );

class _Harness {
  _Harness(this.handler, {FakeTokenStorage? storage})
      : storage = storage ?? FakeTokenStorage();

  final Future<http.Response> Function(http.Request request) handler;
  final FakeTokenStorage storage;
  final List<http.Request> requests = [];
  int loggedIn = 0;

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
        home: LoginScreen(
          authApi: AuthApi(client: client),
          tokenStorage: storage,
          onLoggedIn: () => loggedIn++,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _fill(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.byKey(LoginScreen.emailFieldKey), email);
  await tester.enterText(find.byKey(LoginScreen.passwordFieldKey), password);
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.byKey(LoginScreen.submitButtonKey));
  await tester.pumpAndSettle();
}

Finder _error(String message) => find.descendant(
      of: find.byKey(LoginScreen.errorTextKey),
      matching: find.text(message),
      matchRoot: true,
    );

/// onPressed of the button under [LoginScreen.submitButtonKey].
VoidCallback? _submitOnPressed(WidgetTester tester) {
  final finder = find.descendant(
    of: find.byKey(LoginScreen.submitButtonKey),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    matchRoot: true,
  );
  return tester.widget<ButtonStyleButton>(finder.first).onPressed;
}

TextField _field(WidgetTester tester, Key key) => tester.widget<TextField>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(TextField),
        matchRoot: true,
      ),
    );

void main() {
  testWidgets('shows email, password and a 로그인 button', (tester) async {
    await _Harness((_) async => _loginOk()).pump(tester);

    expect(find.byKey(LoginScreen.emailFieldKey), findsOneWidget);
    expect(find.byKey(LoginScreen.passwordFieldKey), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(LoginScreen.submitButtonKey),
        matching: find.text('로그인'),
      ),
      findsOneWidget,
    );
    expect(_field(tester, LoginScreen.passwordFieldKey).obscureText, isTrue);
    expect(
      _field(tester, LoginScreen.emailFieldKey).keyboardType,
      TextInputType.emailAddress,
    );
  });

  // AC-2: a correct login stores the tokens and moves on.
  testWidgets('AC-2 valid input stores tokens and calls onLoggedIn once',
      (tester) async {
    final h = _Harness((_) async => _loginOk());
    await h.pump(tester);

    await _fill(tester, '  manual@test.com ', 'password1');
    await _submit(tester);

    expect(h.requests, hasLength(1));
    expect(h.requests.single.url, Uri.parse('$_baseUrl/auth/login'));
    expect(
      jsonDecode(h.requests.single.body),
      {'email': 'manual@test.com', 'password': 'password1'},
    );
    expect(h.storage.current, _tokens);
    expect(h.loggedIn, 1);
  });

  // AC-2 (D:345, D:404): app-side check blocks the request.
  final invalid = <String, (String, String, String)>{
    'empty email': ('', 'password1', '이메일을 입력해 주세요'),
    'email without domain dot': ('manual@test', 'password1', '이메일 형식을 확인해 주세요'),
    'empty password': ('manual@test.com', '', '비밀번호를 입력해 주세요'),
  };
  invalid.forEach((name, input) {
    final (email, password, message) = input;
    testWidgets('AC-2 $name -> "$message", no request, nothing stored',
        (tester) async {
      final h = _Harness((_) async => _loginOk());
      await h.pump(tester);

      await _fill(tester, email, password);
      await _submit(tester);

      expect(_error(message), findsOneWidget);
      expect(h.requests, isEmpty);
      expect(h.storage.writeCount, 0);
      expect(h.storage.current, isNull);
      expect(h.loggedIn, 0);
    });
  });

  testWidgets('AC-2 a failing storage write shows the fallback message',
      (tester) async {
    final h = _Harness(
      (_) async => _loginOk(),
      storage: FakeTokenStorage(failWrite: true),
    );
    await h.pump(tester);

    await _fill(tester, 'manual@test.com', 'password1');
    await _submit(tester);

    expect(_error('이메일 또는 비밀번호를 확인해 주세요'), findsOneWidget);
    expect(h.loggedIn, 0);
    expect(_submitOnPressed(tester), isNotNull);
  });

  // AC-4: a rejected login shows the server wording and stores nothing.
  testWidgets('AC-4 401 shows the server detail and stores nothing',
      (tester) async {
    final h = _Harness(
      (_) async => http.Response.bytes(
        utf8.encode(jsonEncode({'detail': '이메일 또는 비밀번호가 올바르지 않습니다.'})),
        401,
        headers: {'content-type': 'application/json'},
      ),
    );
    await h.pump(tester);

    await _fill(tester, 'manual@test.com', 'wrongpass');
    await _submit(tester);

    expect(_error('이메일 또는 비밀번호가 올바르지 않습니다.'), findsOneWidget);
    expect(await h.storage.read(), isNull);
    expect(h.storage.writeCount, 0);
    expect(h.loggedIn, 0);
  });

  testWidgets('AC-4 422 (short password) shows the fallback message',
      (tester) async {
    final h = _Harness(
      (_) async => http.Response(
        jsonEncode({
          'detail': [
            {
              'type': 'string_too_short',
              'loc': ['body', 'password'],
              'msg': 'String should have at least 8 characters',
            },
          ],
        }),
        422,
      ),
    );
    await h.pump(tester);

    await _fill(tester, 'manual@test.com', 'short');
    await _submit(tester);

    expect(h.requests, hasLength(1));
    expect(_error('이메일 또는 비밀번호를 확인해 주세요'), findsOneWidget);
    expect(h.loggedIn, 0);
  });

  // AC-5: network failure, then a retry with a new request.
  testWidgets('AC-5 network failure shows the message; retry sends again',
      (tester) async {
    var call = 0;
    final h = _Harness((_) async {
      call++;
      if (call == 1) throw http.ClientException('connection refused');
      return _loginOk();
    });
    await h.pump(tester);

    await _fill(tester, 'manual@test.com', 'password1');
    await _submit(tester);

    expect(_error('서버에 연결할 수 없습니다'), findsOneWidget);
    expect(h.storage.current, isNull);
    expect(h.loggedIn, 0);
    expect(_submitOnPressed(tester), isNotNull);

    await _submit(tester);

    expect(h.requests, hasLength(2));
    expect(h.storage.current, _tokens);
    expect(h.loggedIn, 1);
    expect(find.text('서버에 연결할 수 없습니다'), findsNothing);
  });

  // FR-6 (PRD US-1): no duplicate request while one is in flight.
  testWidgets('AC-2 FR-6 double tap while waiting sends one request',
      (tester) async {
    final pending = Completer<http.Response>();
    final h = _Harness((_) => pending.future);
    await h.pump(tester);

    await _fill(tester, 'manual@test.com', 'password1');
    await tester.tap(find.byKey(LoginScreen.submitButtonKey));
    await tester.pump();

    expect(_submitOnPressed(tester), isNull);

    await tester.tap(find.byKey(LoginScreen.submitButtonKey),
        warnIfMissed: false);
    await tester.pump();

    expect(h.requests, hasLength(1));

    pending.complete(_loginOk());
    await tester.pumpAndSettle();

    expect(h.requests, hasLength(1));
    expect(h.loggedIn, 1);
    expect(h.storage.current, _tokens);
  });
}
