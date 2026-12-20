import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/screens/score_pager_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';

ScoreItem _item(String title, {String? downloadUrl, String? fileUrl}) =>
    ScoreItem(
      id: title,
      title: title,
      subtitle: '',
      mood: '',
      downloadUrl: downloadUrl,
      fileUrl: fileUrl,
    );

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
}
