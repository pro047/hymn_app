import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/screens/home_tab.dart';
import 'package:hymn_app/screens/score_pager_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/panel.dart';
import 'package:hymn_app/widgets/score_row.dart';

// The day HomeTab shows when no song comes sooner.
DateTime _upcomingSunday(DateTime now) {
  final daysUntilSunday = (7 - (now.weekday % 7)) % 7;
  return DateTime(now.year, now.month, now.day)
      .add(Duration(days: daysUntilSunday));
}

ScoreItem _item(String title, DateTime? date, {String? downloadUrl}) =>
    ScoreItem(
      id: title,
      title: title,
      subtitle: '',
      mood: '',
      date: date,
      downloadUrl: downloadUrl,
    );

Future<void> _pumpHome(
  WidgetTester tester,
  List<ScoreItem> scores, {
  double width = 800,
  DateTime? now,
}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: HomeTab(
          scores: scores,
          now: now == null ? DateTime.now : () => now,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<String> _rowTitles(WidgetTester tester) => tester
    .widgetList<ScoreRow>(find.byType(ScoreRow))
    .map((row) => row.item.title)
    .toList();

void main() {
  late DateTime sunday;
  late List<ScoreItem> scores;

  // The pager opened by a tap calls SystemChrome on dispose; answer the
  // platform channel so that never surfaces as a missing-plugin error.
  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    sunday = _upcomingSunday(DateTime.now());
    scores = [
      _item('song-A', sunday, downloadUrl: 'scores/a.png'),
      _item('song-B', sunday),
      _item('song-C', sunday, downloadUrl: 'scores/c.png'),
    ];
  });

  // AC-10: blank slots stay in conti order and show "악보 없음".
  testWidgets('AC-10 rows keep input order; the middle blank row says 악보 없음',
      (tester) async {
    await _pumpHome(tester, scores);

    expect(_rowTitles(tester), ['song-A', 'song-B', 'song-C']);
    final aTop = tester.getTopLeft(find.text('song-A')).dy;
    final bTop = tester.getTopLeft(find.text('song-B')).dy;
    final cTop = tester.getTopLeft(find.text('song-C')).dy;
    expect(aTop < bTop && bTop < cTop, isTrue);

    expect(find.text('악보 없음'), findsOneWidget);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('song-B'),
          matching: find.byType(ScoreRow),
        ),
        matching: find.text('악보 없음'),
      ),
      findsOneWidget,
    );
  });

  // AC-11: tapping a blank slot does not open the score screen.
  testWidgets('AC-11 tapping the blank row opens nothing', (tester) async {
    await _pumpHome(tester, scores);

    await tester.tap(find.text('song-B'));
    await tester.pumpAndSettle();

    expect(find.byType(ScorePagerScreen), findsNothing);
    expect(find.byType(HomeTab), findsOneWidget);
  });

  testWidgets('AC-11 tapping a normal row still opens the pager',
      (tester) async {
    await _pumpHome(tester, scores);

    await tester.tap(find.text('song-C'));
    await tester.pumpAndSettle();

    expect(find.byType(ScorePagerScreen), findsOneWidget);
    // The pager receives the whole week, blank slot included (AC-12).
    final pager = tester.widget<ScorePagerScreen>(find.byType(ScorePagerScreen));
    expect(pager.items.map((e) => e.title).toList(),
        ['song-A', 'song-B', 'song-C']);
    expect(pager.initialIndex, 2);
  });

  testWidgets('F-6 AC-1 home has no search, bell or guide text',
      (tester) async {
    await _pumpHome(tester, scores);

    expect(
      find.text('${sunday.month}월 ${sunday.day}일(일)'),
      findsOneWidget,
    );
    expect(find.text('이번 주'), findsNothing);
    expect(find.text('이번 주 악보'), findsNothing);
    expect(find.text('곡명, 작곡가 검색'), findsNothing);
    expect(find.byIcon(Icons.search_rounded), findsNothing);
    expect(find.byIcon(Icons.notifications_none_rounded), findsNothing);
    expect(find.text('이번 주 콘티를 여유롭게 확인하세요'), findsNothing);
  });

  testWidgets('F-6 AC-2 all rows share one panel, split by lines',
      (tester) async {
    await _pumpHome(tester, scores);

    final panel = find.byType(Panel);
    expect(panel, findsOneWidget);
    final rows = find.descendant(of: panel, matching: find.byType(ScoreRow));
    expect(rows, findsNWidgets(3));
    final dividers = tester
        .widgetList<Divider>(
          find.descendant(of: panel, matching: find.byType(Divider)),
        )
        .toList();
    expect(dividers, hasLength(2));
    for (final divider in dividers) {
      expect(divider.color, const Color(0x14000000));
      expect(divider.thickness, 1);
    }

    // FR-1, FR-3, FR-4: insets, row height, 1px between rows.
    final panelRect = tester.getRect(panel);
    expect(panelRect.left, 20);
    expect(panelRect.right, 780);
    expect(tester.getSize(rows.first).height, 56);
    expect(
      tester.getRect(rows.at(1)).top - tester.getRect(rows.first).bottom,
      1,
    );
    expect(
      tester.getSize(
        find.descendant(of: rows.first, matching: find.byType(Container)),
      ),
      const Size(40, 40),
    );
  });

  testWidgets('F-9 D:3 a row has no week text; a blank one says 악보 없음',
      (tester) async {
    await _pumpHome(tester, [
      _item('song-A', sunday, downloadUrl: 'scores/a.png'),
      _item('song-B', sunday),
    ]);

    List<String?> texts(int row) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(ScoreRow).at(row),
            matching: find.byType(Text),
          ),
        )
        .map((text) => text.data)
        // The thumbnail's error text; the test image does not exist.
        .where((text) => text != '이미지 로딩 실패')
        .toList();
    expect(find.textContaining('주차'), findsNothing);
    expect(texts(0), ['song-A']);
    expect(texts(1), ['song-B', '악보 없음']);
  });

  testWidgets('F-6 AC-10 an empty week says so inside the panel',
      (tester) async {
    await _pumpHome(tester, const []);

    expect(
      find.descendant(
        of: find.byType(Panel),
        matching: find.text('콘티가 없습니다'),
      ),
      findsOneWidget,
    );
    expect(find.byType(ScoreRow), findsNothing);
  });

  testWidgets('F-6 a long title wraps in full at 360', (tester) async {
    final title = List.filled(12, '아주 긴 찬양 제목').join(' ');
    await _pumpHome(tester, [_item(title, sunday)], width: 360);

    expect(tester.takeException(), isNull);
    final text = tester.widget<Text>(find.text(title));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);
    expect(tester.getSize(find.byType(ScoreRow)).height, greaterThan(56));
  });

  testWidgets('F-9 AC-2 AC-3 only the first day shows, in server order',
      (tester) async {
    await _pumpHome(
      tester,
      [
        _item('sun', DateTime(2026, 12, 27)),
        _item('wed-2', DateTime(2026, 12, 30, 19)),
        _item('wed-1', DateTime(2026, 12, 30, 9)),
        _item('no-date', null),
        _item('next-sun', DateTime(2027, 1, 3)),
      ],
      now: DateTime(2026, 12, 28, 23, 59),
    );

    final title = find.text('12월 30일(수)');
    expect(title, findsOneWidget);
    expect(_rowTitles(tester), ['wed-2', 'wed-1']);

    // FR-3
    final style = tester.widget<Text>(title).style!;
    expect(style.fontSize, 20);
    expect(style.fontWeight, FontWeight.w500);
    expect(
      tester.getRect(find.byType(Panel)).top - tester.getRect(title).bottom,
      16,
    );
  });

  testWidgets('F-9 AC-4 an empty upcoming Sunday wins over a later song',
      (tester) async {
    await _pumpHome(
      tester,
      [_item('christmas', DateTime(2026, 12, 25))],
      now: DateTime(2026, 12, 1),
    );

    expect(find.text('12월 6일(일)'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Panel),
        matching: find.text('콘티가 없습니다'),
      ),
      findsOneWidget,
    );
    expect(find.byType(ScoreRow), findsNothing);
  });
}
