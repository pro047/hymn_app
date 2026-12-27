import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/screens/score_pager_screen.dart';
import 'package:hymn_app/services/screen_awake.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/score_cached_image.dart';

ScoreItem _item(String title, {String? downloadUrl, String? fileUrl}) =>
    ScoreItem(
      id: title,
      title: title,
      subtitle: '',
      mood: '',
      downloadUrl: downloadUrl,
      fileUrl: fileUrl,
    );

final _sheets = [
  _item('sheet-A', downloadUrl: 'scores/a.png'),
  _item('sheet-B', downloadUrl: 'scores/b.png'),
  _item('sheet-C', downloadUrl: 'scores/c.png'),
];

Future<void> _pumpPager(
  WidgetTester tester,
  List<ScoreItem> items,
  int initialIndex,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: ScorePagerScreen(items: items, initialIndex: initialIndex),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _swipeToNext(WidgetTester tester) async {
  await tester.fling(find.byType(PageView), const Offset(-400, 0), 1500);
  await tester.pumpAndSettle();
}

Finder _appBarTitle(String title) => find.descendant(
      of: find.byType(AppBar),
      matching: find.text(title),
    );

void main() {
  // ScorePagerScreen calls SystemChrome on dispose; answer the platform
  // channel so the call never surfaces as a missing-plugin error.
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });
  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  final items = [
    _item('song-A', downloadUrl: 'scores/a.png'),
    _item('song-B'),
    _item('song-C', downloadUrl: 'scores/c.png'),
  ];

  // AC-12: swiping through a week shows "악보 없음" in the blank slot's place.
  testWidgets('AC-12 swiping A -> B(blank) -> C shows 악보 없음 only on B',
      (tester) async {
    await _pumpPager(tester, items, 0);
    expect(_appBarTitle('song-A'), findsOneWidget);
    expect(find.text('악보 없음'), findsNothing);

    await _swipeToNext(tester);
    expect(_appBarTitle('song-B'), findsOneWidget);
    expect(find.text('악보 없음'), findsOneWidget);
    expect(find.text('악보 이미지를 불러올 수 없습니다'), findsNothing);

    await _swipeToNext(tester);
    expect(_appBarTitle('song-C'), findsOneWidget);
    expect(find.text('악보 없음'), findsNothing);
  });

  testWidgets('AC-12 the blank page text is light on the black background',
      (tester) async {
    await _pumpPager(tester, items, 1);

    expect(_appBarTitle('song-B'), findsOneWidget);
    final text = tester.widget<Text>(find.text('악보 없음'));
    final color = text.style?.color;
    expect(color, isNotNull);
    expect(color!.computeLuminance(), greaterThan(0.5));
  });

  testWidgets('AC-12 download="" with a file_url is drawn, not blank',
      (tester) async {
    await _pumpPager(
      tester,
      [_item('legacy', downloadUrl: '', fileUrl: 'scores/f.png')],
      0,
    );

    expect(find.text('악보 없음'), findsNothing);
    expect(find.text('악보 이미지를 불러올 수 없습니다'), findsNothing);
  });

  testWidgets('AC-12 empty-string urls are a blank page', (tester) async {
    await _pumpPager(
      tester,
      [_item('empty', downloadUrl: '', fileUrl: '')],
      0,
    );

    expect(find.text('악보 없음'), findsOneWidget);
    expect(find.text('악보 이미지를 불러올 수 없습니다'), findsNothing);
  });

  void setView(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  for (final size in [const Size(412, 915), const Size(1280, 800)]) {
    testWidgets('A2 the whole sheet fits the screen at $size', (tester) async {
      setView(tester, size);
      await _pumpPager(tester, items, 0);

      final image = find.byType(ScoreCachedImage);
      expect(tester.widget<ScoreCachedImage>(image).fit, BoxFit.contain);
      expect(tester.getRect(image), tester.getRect(find.byType(PageView)));
    });
  }

  testWidgets('A3 the screen stays on only while a score is open',
      (tester) async {
    final calls = <Object?>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(ScreenAwake.channel, (call) async {
      calls.add((call.method, call.arguments));
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(ScreenAwake.channel, null));

    await _pumpPager(tester, items, 0);
    expect(calls, [('keepOn', true)]);

    await tester.pumpWidget(const SizedBox());
    expect(calls, [('keepOn', true), ('keepOn', false)]);
  });

  testWidgets('A3 a missing channel is not an error', (tester) async {
    // A null reply is what a missing plugin answers.
    tester.binding.defaultBinaryMessenger
        .setMockMessageHandler(ScreenAwake.channel.name, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMessageHandler(ScreenAwake.channel.name, null));

    await ScreenAwake.keepOn(true);
    expect(tester.takeException(), isNull);
  });

  group('A7 zoom', () {
    TransformationController controller(WidgetTester tester) => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;

    double scale(WidgetTester tester) => controller(tester).value.storage[0];

    Offset translation(WidgetTester tester) {
      final m = controller(tester).value.storage;
      return Offset(m[12], m[13]);
    }

    Future<void> doubleTap(WidgetTester tester, Offset at) async {
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(at);
      await tester.pumpAndSettle();
    }

    testWidgets('a double tap zooms 2.5 times around the finger',
        (tester) async {
      setView(tester, const Size(400, 800));
      await _pumpPager(tester, items, 0);
      final view = tester.getRect(find.byType(InteractiveViewer));

      const local = Offset(300, 500);
      await doubleTap(tester, view.topLeft + local);

      expect(scale(tester), 2.5);
      final kept = controller(tester).toScene(local);
      expect(kept.dx, closeTo(local.dx, 0.01));
      expect(kept.dy, closeTo(local.dy, 0.01));
    });

    testWidgets('one finger moves the zoomed sheet, never past its edge',
        (tester) async {
      setView(tester, const Size(400, 800));
      await _pumpPager(tester, items, 0);
      final view = tester.getRect(find.byType(InteractiveViewer));
      await doubleTap(tester, view.center);

      final before = translation(tester);
      await tester.timedDragFrom(view.center, const Offset(-120, 0),
          const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      final sideways = translation(tester);
      expect(sideways.dx, lessThan(before.dx - 50));

      await tester.timedDragFrom(view.center, const Offset(0, 120),
          const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(translation(tester).dy, greaterThan(sideways.dy + 50));

      for (final far in [const Offset(3000, 3000), const Offset(-3000, -3000)]) {
        await tester.dragFrom(view.center, far);
        await tester.pumpAndSettle();
        final t = translation(tester);
        expect(t.dx, inInclusiveRange(-1.5 * view.width - 0.01, 0.01));
        expect(t.dy, inInclusiveRange(-1.5 * view.height - 0.01, 0.01));
      }
      expect(_appBarTitle('song-A'), findsOneWidget);
    });

    testWidgets('pages turn again after a double tap or a pinch back',
        (tester) async {
      setView(tester, const Size(400, 800));
      await _pumpPager(tester, items, 0);
      final center = tester.getCenter(find.byType(InteractiveViewer));

      await doubleTap(tester, center);
      await doubleTap(tester, center);
      expect(scale(tester), 1.0);

      Future<void> pinch(double from, double to) async {
        final a = await tester.startGesture(center - Offset(from, 0));
        final b = await tester.startGesture(center + Offset(from, 0));
        for (var i = 1; i <= 10; i++) {
          final step = Offset((to - from) / 10, 0);
          await a.moveBy(-step);
          await b.moveBy(step);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await a.up();
        await b.up();
        await tester.pumpAndSettle();
      }

      await pinch(40, 120);
      expect(scale(tester), greaterThan(1.5));
      await pinch(150, 20);
      expect(scale(tester), closeTo(1.0, 0.01));

      await _swipeToNext(tester);
      expect(_appBarTitle('song-B'), findsOneWidget);
    });

    testWidgets('a drag down closes the score only when not zoomed',
        (tester) async {
      setView(tester, const Size(400, 800));
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(ScorePagerRoute(items: items, initialIndex: 0)),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(InteractiveViewer));

      await doubleTap(tester, center);
      await tester.dragFrom(center, const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.byType(ScorePagerScreen), findsOneWidget);

      await doubleTap(tester, center);
      await tester.dragFrom(center, const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.byType(ScorePagerScreen), findsNothing);
    });
  });

  testWidgets('A8 a failed score shows white text and 다시 시도',
      (tester) async {
    await _pumpPager(tester, items, 0);

    final text = tester.widget<Text>(find.text('이미지 로딩 실패'));
    expect(text.style?.color, Colors.white);
    expect(find.widgetWithText(FilledButton, '다시 시도'), findsOneWidget);
  });

  // tester.fling cuts a swipe into small events and never saw the F-10 bug,
  // so these tests set how far the finger moves in each event.
  group('F-10 fast swipe', () {
    Future<void> dragBySteps(
      WidgetTester tester,
      Offset from,
      Offset total,
      double perEvent,
    ) async {
      final gesture = await tester.startGesture(from);
      final step = total / total.distance * perEvent;
      var time = Duration.zero;
      var left = total.distance;
      while (left > 0) {
        time += const Duration(milliseconds: 16);
        final part = left < perEvent ? step * (left / perEvent) : step;
        await gesture.moveBy(part, timeStamp: time);
        await tester.pump(const Duration(milliseconds: 16));
        left -= perEvent;
      }
      await gesture.up(timeStamp: time);
      await tester.pumpAndSettle();
    }

    Future<void> swipe(WidgetTester tester, double dx, double perEvent) {
      final view = tester.getRect(find.byType(PageView));
      // Starts on the side the finger leaves, to leave room for it.
      final start = view.center - Offset(dx * 0.45, 0);
      return dragBySteps(tester, start, Offset(dx, 0), perEvent);
    }

    Future<void> openRoute(WidgetTester tester, {int index = 0}) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(ScorePagerRoute(items: _sheets, initialIndex: index)),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Matrix4 matrix(WidgetTester tester) => tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!
        .value;

    double scale(WidgetTester tester) => matrix(tester).storage[0];

    Future<void> doubleTap(WidgetTester tester, Offset at) async {
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(at);
      await tester.pumpAndSettle();
    }

    for (final size in [
      const Size(412, 915),
      const Size(800, 1280),
      const Size(1280, 800),
    ]) {
      for (final perEvent in <double>[100, 67, 50, 33, 25, 20, 13, 7]) {
        testWidgets('AC-1 AC-2 AC-3 $perEvent per event turns pages at $size',
            (tester) async {
          setView(tester, size);
          await _pumpPager(tester, _sheets, 0);

          await swipe(tester, -400, perEvent);
          expect(_appBarTitle('sheet-B'), findsOneWidget);

          await swipe(tester, 400, perEvent);
          expect(_appBarTitle('sheet-A'), findsOneWidget);
        });
      }
    }

    testWidgets('a fast swipe stays on the first and the last score',
        (tester) async {
      setView(tester, const Size(412, 915));
      await _pumpPager(tester, _sheets, 0);
      await swipe(tester, 400, 100);
      expect(_appBarTitle('sheet-A'), findsOneWidget);

      await swipe(tester, -400, 100);
      await swipe(tester, -400, 100);
      expect(_appBarTitle('sheet-C'), findsOneWidget);
      await swipe(tester, -400, 100);
      expect(_appBarTitle('sheet-C'), findsOneWidget);
    });

    testWidgets('a fast swipe leaves a failed page and a blank page',
        (tester) async {
      setView(tester, const Size(412, 915));
      await _pumpPager(tester, items, 0);
      expect(find.text('이미지 로딩 실패'), findsOneWidget);

      await swipe(tester, -400, 100);
      expect(_appBarTitle('song-B'), findsOneWidget);
      expect(find.text('악보 없음'), findsOneWidget);

      await swipe(tester, -400, 100);
      expect(_appBarTitle('song-C'), findsOneWidget);
    });

    for (final perEvent in <double>[100, 50]) {
      testWidgets('AC-4 $perEvent per event down closes the score',
          (tester) async {
        setView(tester, const Size(412, 915));
        await openRoute(tester);
        expect(find.byType(ScorePagerScreen), findsOneWidget);

        final center = tester.getCenter(find.byType(PageView));
        await dragBySteps(tester, center, const Offset(0, 300), perEvent);
        expect(find.byType(ScorePagerScreen), findsNothing);
      });
    }

    // Between 18 and 36 per event a page or close drag takes the first finger
    // before the span passes the scale slop. F-10 keeps that as it was.
    for (final axis in [const Offset(1, 0), const Offset(0, 1)]) {
      for (final perEvent in <double>[4, 16, 50]) {
        testWidgets('AC-5 two fingers zoom, $perEvent per event along $axis',
            (tester) async {
          setView(tester, const Size(412, 915));
          await openRoute(tester);
          final center = tester.getCenter(find.byType(PageView));

          final a = await tester.startGesture(center - axis * 40);
          final b = await tester.startGesture(center + axis * 40);
          for (var moved = 0.0; moved < 100; moved += perEvent) {
            await a.moveBy(-axis * perEvent);
            await b.moveBy(axis * perEvent);
            await tester.pump(const Duration(milliseconds: 16));
          }
          await a.up();
          await b.up();
          await tester.pumpAndSettle();

          expect(scale(tester), greaterThan(1.5));
          expect(_appBarTitle('sheet-A'), findsOneWidget);
        });
      }
    }

    for (final perEvent in <double>[100, 50, 7]) {
      for (final way in [
        const Offset(-300, 0),
        const Offset(300, 0),
        const Offset(0, 300),
      ]) {
        testWidgets('AC-6 zoomed, $perEvent per event moves the sheet by $way',
            (tester) async {
          setView(tester, const Size(412, 915));
          await openRoute(tester, index: 1);
          final center = tester.getCenter(find.byType(PageView));
          await doubleTap(tester, center);
          expect(scale(tester), 2.5);

          final before = matrix(tester).getTranslation();
          await dragBySteps(tester, center, way, perEvent);
          final moved = matrix(tester).getTranslation() - before;

          expect(moved.x * way.dx.sign + moved.y * way.dy.sign,
              greaterThan(100));
          expect(scale(tester), 2.5);
          expect(find.byType(ScorePagerScreen), findsOneWidget);
          expect(_appBarTitle('sheet-B'), findsOneWidget);
        });
      }
    }

    testWidgets('AC-7 a fast swipe turns the page after zooming back',
        (tester) async {
      setView(tester, const Size(412, 915));
      await _pumpPager(tester, _sheets, 0);
      final center = tester.getCenter(find.byType(PageView));

      await doubleTap(tester, center);
      expect(scale(tester), 2.5);
      await doubleTap(tester, center);
      expect(scale(tester), 1.0);

      await swipe(tester, -400, 100);
      expect(_appBarTitle('sheet-B'), findsOneWidget);
    });

    testWidgets('AC-8 a tap hides the top bar and another shows it',
        (tester) async {
      setView(tester, const Size(412, 915));
      await _pumpPager(tester, _sheets, 0);
      // Off the retry button in the middle.
      final at = tester.getRect(find.byType(PageView)).topCenter +
          const Offset(0, 150);

      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsNothing);

      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
    });
  });
}
