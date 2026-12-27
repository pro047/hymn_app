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

  testWidgets('A12 the fields offer saved accounts as one group',
      (tester) async {
    await _Harness((_) async => _loginOk()).pump(tester);

    final email = _field(tester, LoginScreen.emailFieldKey);
    final password = _field(tester, LoginScreen.passwordFieldKey);
    expect(email.autofillHints, [AutofillHints.username, AutofillHints.email]);
    expect(password.autofillHints, [AutofillHints.password]);
    final group = find.byType(AutofillGroup);
    expect(group, findsOneWidget);
    expect(find.descendant(of: group, matching: find.byType(TextField)),
        findsNWidgets(2));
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

  group('F-5 layout', () {
    void setView(WidgetTester tester, Size size) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
    }

    Rect panel(WidgetTester tester) =>
        tester.getRect(find.byKey(LoginScreen.panelKey));

    void expectInside(Rect outer, Rect inner) {
      expect(inner.left, greaterThanOrEqualTo(outer.left + 24));
      expect(inner.right, lessThanOrEqualTo(outer.right - 24));
      expect(inner.top, greaterThanOrEqualTo(outer.top + 24));
      expect(inner.bottom, lessThanOrEqualTo(outer.bottom - 24));
    }

    testWidgets('AC-1 at 800 the panel is 400 wide and centered',
        (tester) async {
      setView(tester, const Size(800, 1200));
      await _Harness((_) async => _loginOk()).pump(tester);

      expect(panel(tester).width, 400);
      expect(panel(tester).center.dx, closeTo(400, 0.5));
      expect(panel(tester).center.dy, closeTo(600, 0.5));
      for (final key in [
        LoginScreen.emailFieldKey,
        LoginScreen.passwordFieldKey,
        LoginScreen.submitButtonKey,
      ]) {
        expectInside(panel(tester), tester.getRect(find.byKey(key)));
      }
    });

    testWidgets('AC-1 FR-1 the panel is card, line 1, radius 8, padding 24',
        (tester) async {
      await _Harness((_) async => _loginOk()).pump(tester);

      final container =
          tester.widget<Container>(find.byKey(LoginScreen.panelKey));
      final box = container.decoration! as BoxDecoration;
      expect(box.color, AppColors.card);
      expect(box.border, Border.all(color: AppColors.line));
      expect(box.borderRadius, BorderRadius.circular(8));
      expect(container.padding, const EdgeInsets.all(24));
    });

    testWidgets('AC-2 at 360 the panel keeps 20 on both sides, no overflow',
        (tester) async {
      setView(tester, const Size(360, 640));
      await _Harness((_) async => _loginOk()).pump(tester);
      await _submit(tester);

      expect(panel(tester).left, 20);
      expect(panel(tester).right, 340);
      expect(find.byKey(LoginScreen.errorTextKey), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AC-3 labels sit above the fields and stay while typing',
        (tester) async {
      await _Harness((_) async => _loginOk()).pump(tester);
      const fields = {
        '이메일': LoginScreen.emailFieldKey,
        '비밀번호': LoginScreen.passwordFieldKey,
      };
      final before = {
        for (final label in fields.keys)
          label: tester.getRect(find.text(label)),
      };

      await _fill(tester, 'manual@test.com', 'password1');
      await tester.pumpAndSettle();

      fields.forEach((label, key) {
        final rect = tester.getRect(find.text(label));
        expect(rect, before[label]);
        expect(rect.bottom,
            lessThanOrEqualTo(tester.getRect(find.byKey(key)).top));
        final style = tester.widget<Text>(find.text(label)).style!;
        expect(style.fontSize, 13);
        expect(style.fontWeight, FontWeight.w400);
        expect(style.color, AppColors.inkSub);
      });
    });

    testWidgets('AC-4 the error is inside the panel, below the button, danger',
        (tester) async {
      await _Harness((_) async => throw http.ClientException('down'))
          .pump(tester);
      await _fill(tester, 'manual@test.com', 'password1');
      await _submit(tester);

      final error = find.byKey(LoginScreen.errorTextKey);
      expectInside(panel(tester), tester.getRect(error));
      expect(
        tester.getRect(error).top,
        greaterThanOrEqualTo(
            tester.getRect(find.byKey(LoginScreen.submitButtonKey)).bottom),
      );
      expect(tester.widget<Text>(error).style?.color, AppColors.danger);
    });

    testWidgets('FR-2 fields are 44 high with lineStrong and accent borders',
        (tester) async {
      await _Harness((_) async => _loginOk()).pump(tester);

      for (final key in [
        LoginScreen.emailFieldKey,
        LoginScreen.passwordFieldKey,
      ]) {
        expect(tester.getSize(find.byKey(key)).height, closeTo(44, 0.01));
        final decoration = _field(tester, key).decoration!;
        expect(decoration.filled, isTrue);
        expect(decoration.fillColor, AppColors.card);
        final enabled = decoration.enabledBorder! as OutlineInputBorder;
        expect(
          enabled.borderSide,
          const BorderSide(color: AppColors.lineStrong),
        );
        expect(enabled.borderRadius, BorderRadius.circular(6));
        final focused = decoration.focusedBorder! as OutlineInputBorder;
        expect(focused.borderSide, const BorderSide(color: AppColors.accent));
        expect(focused.borderRadius, BorderRadius.circular(6));
      }
    },
        variant: const TargetPlatformVariant({
          TargetPlatform.android,
          TargetPlatform.macOS,
        }));

    testWidgets('PRD 8 the panel scrolls when the keyboard leaves little room',
        (tester) async {
      setView(tester, const Size(800, 360));
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await _Harness((_) async => _loginOk()).pump(tester);

      final button = find.byKey(LoginScreen.submitButtonKey);
      expect(tester.getRect(button).bottom, greaterThan(160));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(tester.getRect(button).bottom, lessThanOrEqualTo(160));
      await _submit(tester);

      expect(_error('이메일을 입력해 주세요'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
