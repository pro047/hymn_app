import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/app.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/app_updater.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/models/team_summary.dart';
import 'package:hymn_app/screens/login_screen.dart';
import 'package:hymn_app/screens/root_screen.dart';
import 'package:hymn_app/screens/score_pager_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/score_rows.dart';
import 'package:hymn_app/widgets/team_selector.dart';

import '../support/fake_team_storage.dart';
import '../support/fake_token_storage.dart';
import '../support/fake_update.dart';

const _apkUrl = 'https://files.test/hymn.apk';
const _t1 = TeamSummary(
  id: 't1',
  name: '찬양팀',
  churchId: 'c1',
  churchName: '은혜교회',
  role: 'member',
);

const _available = '새 버전이 있습니다';
const _failed = '업데이트를 받지 못했습니다';

// GitHub Release files arrive as octet-stream.
http.Response _versionJson(Object? body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/octet-stream'},
    );

http.Response _build(int build, [int status = 200]) => _versionJson(
      {'version': '0.5.0', 'build': build, 'apk_url': _apkUrl},
      status,
    );

void main() {
  late Directory directory;
  late FakeUpdatePlatform platform;
  late FakeUpdateServer server;
  late StreamController<List<int>> body;

  File apkFile() => File(platform.path);

  void serveApk({int? contentLength, int status = 200}) {
    body = StreamController<List<int>>();
    server.apk = () async => http.StreamedResponse(body.stream, status,
        contentLength: contentLength);
  }

  setUp(() {
    directory = Directory.systemTemp.createTempSync('hymn_update_test');
    platform = FakeUpdatePlatform('${directory.path}/update.apk');
    server = FakeUpdateServer(
      version: () async => _build(5),
      apk: () async => throw StateError('no apk expected'),
    );
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });
  tearDown(() {
    directory.deleteSync(recursive: true);
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    bool loggedIn = false,
    bool isWeb = false,
  }) async {
    await tester.pumpWidget(
      HymnApp(
        tokenStorage: FakeTokenStorage(
          initial: loggedIn
              ? const AuthTokens(accessToken: 'a', refreshToken: 'r')
              : null,
        ),
        teamStorage: FakeTeamStorage(initial: loggedIn ? _t1 : null),
        apiClient: ApiClient(
          baseUrl: 'http://api.test/api',
          httpClient: MockClient((request) async => http.Response(
                request.url.path.endsWith('/teams')
                    ? jsonEncode([_t1.toJson()])
                    : '[]',
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              )),
        ),
        prefetch: (_) async {},
        updater: AppUpdater(
          platform: platform,
          newClient: server.client,
          isWeb: isWeb,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// For screens with an endless progress animation, which never settle.
  Future<void> flush(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> tapUpdate(WidgetTester tester) async {
    await tester.tap(find.text('업데이트'));
    await flush(tester);
  }

  void expectFailedScreen() {
    expect(find.text(_failed), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(find.text('닫기'), findsOneWidget);
    expect(find.text('취소'), findsNothing);
  }

  group('US-1 new version notice', () {
    for (final loggedIn in [false, true]) {
      testWidgets('AC-1 FR-1 FR-4 a larger build is announced ($loggedIn)',
          (tester) async {
        await pumpApp(tester, loggedIn: loggedIn);

        expect(find.byType(loggedIn ? RootScreen : LoginScreen),
            findsOneWidget);
        expect(find.text(_available), findsOneWidget);
        expect(find.text('업데이트'), findsOneWidget);
        expect(find.text('나중에'), findsOneWidget);
        expect(server.requests, hasLength(1));
        expect(server.requests.single.url.toString(),
            'https://www.score-hymn.com/app/version.json');
        expect(server.requests.single.method, 'GET');
        expect(server.requests.single.followRedirects, isTrue);
        expect(server.requests.single.headers.keys.map((k) => k.toLowerCase()),
            isNot(contains('authorization')));
      });
    }

    for (final build in [4, 3]) {
      testWidgets('AC-2 build $build on an installed 4 shows nothing',
          (tester) async {
        server.version = () async => _build(build);
        await pumpApp(tester);

        expect(server.versionRequests, hasLength(1));
        expect(find.byType(AlertDialog), findsNothing);
      });
    }

    for (final loggedIn in [false, true]) {
      testWidgets('AC-3 the screen does not wait for the answer ($loggedIn)',
          (tester) async {
        final answer = Completer<http.Response>();
        server.version = () => answer.future;
        await pumpApp(tester, loggedIn: loggedIn);

        expect(server.versionRequests, hasLength(1));
        expect(
          loggedIn
              ? find.byKey(RootScreen.logoutButtonKey)
              : find.byKey(LoginScreen.submitButtonKey),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsNothing);

        answer.complete(_build(5));
        await tester.pumpAndSettle();
        expect(find.text(_available), findsOneWidget);
      });
    }

    final silent = <String, Future<http.Response> Function()>{
      'a network failure': () async => throw http.ClientException('offline'),
      '404 with a valid body': () async => _build(5, 404),
      '500': () async => http.Response('boom', 500),
      '200 with HTML': () async => http.Response(
          '<!doctype html><html></html>', 200,
          headers: {'content-type': 'text/html'}),
      'an empty body': () async => http.Response('', 200),
      'a missing field': () async =>
          _versionJson({'version': '0.5.0', 'build': 5}),
      'a wrong type': () async => _versionJson(
          {'version': '0.5.0', 'build': '5', 'apk_url': _apkUrl}),
      'a list': () async => _versionJson([]),
    };
    silent.forEach((name, version) {
      testWidgets('AC-4 $name shows nothing', (tester) async {
        server.version = version;
        await pumpApp(tester);

        expect(server.versionRequests, hasLength(1));
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text(_failed), findsNothing);
        expect(find.byKey(LoginScreen.submitButtonKey), findsOneWidget);
      });
    });

    testWidgets('AC-4 an answer after 15 seconds shows nothing',
        (tester) async {
      final answer = Completer<http.Response>();
      server.version = () => answer.future;
      await pumpApp(tester);
      await tester.pump(const Duration(seconds: 15));

      answer.complete(_build(5));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byKey(LoginScreen.submitButtonKey), findsOneWidget);
    });

    testWidgets('FR-3 an unreadable installed build shows nothing',
        (tester) async {
      platform.build = null;
      await pumpApp(tester);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('FR-3 a throwing installed build shows nothing',
        (tester) async {
      platform.failBuild = true;
      await pumpApp(tester);
      expect(find.byType(AlertDialog), findsNothing);
    });

    // D:5 - a tap outside and back do the same as the button.
    final dismissals = <String, Future<void> Function(WidgetTester)>{
      '나중에': (tester) => tester.tap(find.text('나중에')),
      'a tap outside': (tester) => tester.tapAt(const Offset(5, 5)),
      'back': (tester) async {
        await tester.binding.handlePopRoute();
      },
    };
    dismissals.forEach((name, dismiss) {
      testWidgets('AC-5 $name closes the notice and keeps the screen',
          (tester) async {
        final answer = Completer<http.Response>();
        server.version = () => answer.future;
        await pumpApp(tester);
        await tester.enterText(
            find.byKey(LoginScreen.emailFieldKey), 'typed@test.com');
        answer.complete(_build(5));
        await tester.pumpAndSettle();
        expect(find.text(_available), findsOneWidget);

        await dismiss(tester);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('typed@test.com'), findsOneWidget);
        expect(server.apkRequests, isEmpty);
        expect(platform.installs, isEmpty);
      });
    });

    // D:3
    testWidgets('AC-1 a restart announces a postponed version again',
        (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('나중에'));
      await tester.pumpAndSettle();
      expect(find.text(_available), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester);

      expect(find.text(_available), findsOneWidget);
      expect(server.versionRequests, hasLength(2));
    });

    testWidgets('AC-6 other platforms do not ask for the version',
        (tester) async {
      await pumpApp(tester);

      expect(server.requests, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
    },
        variant:
            TargetPlatformVariant.all(excluding: {TargetPlatform.android}));

    testWidgets('AC-6 the web build on Android does not ask either',
        (tester) async {
      await pumpApp(tester, isWeb: true);

      expect(server.requests, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('open screens', () {
    // D:4
    testWidgets('an open score silences the notice for this run',
        (tester) async {
      final answer = Completer<http.Response>();
      server.version = () => answer.future;
      await pumpApp(tester);
      const blank = ScoreItem(id: 's', title: 'song', subtitle: '', mood: '');
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
          navigator.push(ScorePagerRoute(items: [blank], initialIndex: 0)));
      await tester.pumpAndSettle();

      answer.complete(_build(5));
      await tester.pumpAndSettle();
      expect(find.byType(ScorePagerScreen), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('D:4 a tapped score row opens a ScorePagerRoute',
        (tester) async {
      const item = ScoreItem(
        id: 's',
        title: 'song',
        subtitle: '',
        mood: '',
        downloadUrl: 'scores/a.png',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: ScoreRows(items: [item])),
        ),
      );
      await tester.tap(find.text('song'));
      await flush(tester);

      final context = tester.element(find.byType(ScorePagerScreen));
      expect(ModalRoute.of(context), isA<ScorePagerRoute>());
    });

    testWidgets('AC-1 the notice waits until the team sheet closes',
        (tester) async {
      final answer = Completer<http.Response>();
      server.version = () => answer.future;
      await pumpApp(tester, loggedIn: true);
      await tester.tap(find.byKey(TeamSelector.buttonKey));
      await tester.pumpAndSettle();
      expect(find.byKey(TeamSelector.joinOptionKey), findsOneWidget);

      answer.complete(_build(5));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(TeamSelector.joinOptionKey), findsNothing);
      expect(find.text(_available), findsOneWidget);
    });
  });

  group('US-2 download and install', () {
    testWidgets('AC-7 AC-8 FR-4 shows the percentage, then installs once',
        (tester) async {
      serveApk(contentLength: 8);
      await pumpApp(tester);
      await tapUpdate(tester);

      expect(server.apkRequests.single.url.toString(), _apkUrl);
      expect(
          server.apkRequests.single.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('authorization')));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('취소'), findsOneWidget);

      body.add([1, 2]);
      await flush(tester);
      expect(find.text('25%'), findsOneWidget);
      expect(
          tester
              .widget<LinearProgressIndicator>(
                  find.byType(LinearProgressIndicator))
              .value,
          0.25);

      body.add([3, 4, 5, 6]);
      await flush(tester);
      expect(find.text('75%'), findsOneWidget);
      expect(platform.installs, isEmpty);

      body.add([7, 8]);
      unawaited(body.close());
      await tester.pumpAndSettle();

      expect(platform.installs, hasLength(1));
      expect(platform.installs.single.$1, platform.path);
      expect(platform.installs.single.$2, [1, 2, 3, 4, 5, 6, 7, 8]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('AC-7 an unknown size shows progress without a percentage',
        (tester) async {
      serveApk();
      await pumpApp(tester);
      await tapUpdate(tester);
      body.add([1, 2]);
      await flush(tester);

      expect(
          tester
              .widget<LinearProgressIndicator>(
                  find.byType(LinearProgressIndicator))
              .value,
          isNull);
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('취소'), findsOneWidget);

      unawaited(body.close());
      await tester.pumpAndSettle();
      expect(platform.installs.single.$2, [1, 2]);
    });

    testWidgets('FR-6 a leftover longer file is overwritten', (tester) async {
      apkFile().writeAsBytesSync(List.filled(100, 9));
      serveApk(contentLength: 2);
      await pumpApp(tester);
      await tapUpdate(tester);
      body.add([1, 2]);
      unawaited(body.close());
      await tester.pumpAndSettle();

      expect(platform.installs.single.$2, [1, 2]);
    });

    // Each ends the download started by [tapUpdate] in failure.
    final failures = <String, Future<void> Function(WidgetTester)>{
      'the connection drops': (_) async {
        body.add([1, 2]);
        body.addError(http.ClientException('reset'));
      },
      'the file is shorter than Content-Length': (_) async {
        body.add([1, 2, 3]);
        unawaited(body.close());
      },
      'the file is longer than Content-Length': (_) async {
        body.add([1, 2, 3, 4, 5, 6, 7, 8, 9]);
        unawaited(body.close());
      },
      'the file is empty': (_) async => unawaited(body.close()),
      'data stops for 15 seconds': (tester) async {
        await tester.pump(const Duration(seconds: 10));
        body.add([1, 2]);
        // 20 seconds in total, but only 10 since the last data.
        await tester.pump();
        await tester.pump(const Duration(seconds: 10));
        expect(find.text(_failed), findsNothing);
        await tester.pump(const Duration(seconds: 5));
      },
    };
    failures.forEach((name, fail) {
      testWidgets('AC-9 no install when $name', (tester) async {
        serveApk(contentLength: 8);
        await pumpApp(tester);
        await tapUpdate(tester);

        await fail(tester);
        await tester.pumpAndSettle();

        expectFailedScreen();
        expect(platform.installs, isEmpty);
        expect(apkFile().existsSync(), isFalse);
      });
    });

    testWidgets('AC-9 an empty file of unknown size is not installed',
        (tester) async {
      serveApk();
      await pumpApp(tester);
      await tapUpdate(tester);
      unawaited(body.close());
      await tester.pumpAndSettle();

      expectFailedScreen();
      expect(platform.installs, isEmpty);
    });

    final refusals = <String, Future<http.StreamedResponse> Function()>{
      'a network failure': () async => throw http.ClientException('offline'),
      '404': () async =>
          http.StreamedResponse(Stream.value([1, 2]), 404, contentLength: 2),
    };
    refusals.forEach((name, apk) {
      testWidgets('AC-9 $name before any data is a failure', (tester) async {
        server.apk = apk;
        await pumpApp(tester);
        await tester.tap(find.text('업데이트'));
        await tester.pumpAndSettle();

        expectFailedScreen();
        expect(platform.installs, isEmpty);
      });
    });

    testWidgets('AC-9 no answer for 15 seconds is a failure', (tester) async {
      server.apk = () => Completer<http.StreamedResponse>().future;
      await pumpApp(tester);
      await tapUpdate(tester);
      expect(find.text(_failed), findsNothing);

      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();

      expectFailedScreen();
    });

    testWidgets('AC-9 다시 시도 downloads again and installs', (tester) async {
      serveApk(contentLength: 2);
      await pumpApp(tester);
      await tapUpdate(tester);
      body.addError(http.ClientException('reset'));
      await tester.pumpAndSettle();
      expectFailedScreen();

      serveApk(contentLength: 2);
      await tester.tap(find.text('다시 시도'));
      await flush(tester);
      expect(find.text(_failed), findsNothing);
      expect(find.text('취소'), findsOneWidget);
      body.add([1, 2]);
      unawaited(body.close());
      await tester.pumpAndSettle();

      expect(server.apkRequests, hasLength(2));
      expect(platform.installs.single.$2, [1, 2]);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('AC-9 닫기 returns to the screen', (tester) async {
      serveApk(contentLength: 2);
      await pumpApp(tester);
      await tapUpdate(tester);
      body.addError(http.ClientException('reset'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('닫기'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(server.apkRequests, hasLength(1));
    });

    testWidgets('AC-10 취소 stops the download and closes', (tester) async {
      serveApk(contentLength: 8);
      await pumpApp(tester);
      await tapUpdate(tester);
      body.add([1, 2]);
      await flush(tester);
      expect(body.hasListener, isTrue);

      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();

      expect(body.hasListener, isFalse);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(platform.installs, isEmpty);
      expect(apkFile().existsSync(), isFalse);
    });

    testWidgets('AC-10 취소 before the server answers', (tester) async {
      final answer = Completer<http.StreamedResponse>();
      server.apk = () => answer.future;
      await pumpApp(tester);
      await tapUpdate(tester);

      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      answer.complete(
          http.StreamedResponse(Stream.value([1, 2]), 200, contentLength: 2));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(platform.installs, isEmpty);
    });

    // D:6
    testWidgets('AC-10 a tap outside and back keep the download running',
        (tester) async {
      serveApk(contentLength: 2);
      await pumpApp(tester);
      await tapUpdate(tester);
      body.add([1]);
      await flush(tester);

      await tester.tapAt(const Offset(5, 5));
      await flush(tester);
      await tester.binding.handlePopRoute();
      await flush(tester);

      expect(find.text('50%'), findsOneWidget);
      expect(body.hasListener, isTrue);

      body.add([2]);
      unawaited(body.close());
      await tester.pumpAndSettle();
      expect(platform.installs, hasLength(1));
    });

    testWidgets('AC-11 a failing installer call shows the failure screen',
        (tester) async {
      platform.failInstall = true;
      serveApk(contentLength: 2);
      await pumpApp(tester);
      await tapUpdate(tester);
      body.add([1, 2]);
      unawaited(body.close());
      await tester.pumpAndSettle();

      expect(platform.installs, hasLength(1));
      expectFailedScreen();
    });
  });
}
