import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/screens/home_tab.dart';
import 'package:hymn_app/screens/score_pager_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/score_row.dart';

// Same rule as HomeTab._upcomingSunday (lib/screens/home_tab.dart:26-33).
DateTime _upcomingSunday(DateTime now) {
  final daysUntilSunday = (7 - (now.weekday % 7)) % 7;
  return DateTime(now.year, now.month, now.day)
      .add(Duration(days: daysUntilSunday));
}

ScoreItem _item(String title, DateTime date, {String? downloadUrl}) =>
    ScoreItem(
      id: title,
      title: title,
      subtitle: '',
      mood: '',
      date: date,
      downloadUrl: downloadUrl,
    );

Future<void> _pumpHome(WidgetTester tester, List<ScoreItem> scores) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: HomeTab(scores: scores)),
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
}
