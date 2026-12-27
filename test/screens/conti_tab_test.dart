import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/screens/conti_tab.dart';
import 'package:hymn_app/screens/score_pager_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/panel.dart';
import 'package:hymn_app/widgets/score_row.dart';

// The day whose week ContiTab opens on when no song comes sooner.
DateTime _upcomingSunday(DateTime now) {
  final daysUntilSunday = (7 - (now.weekday % 7)) % 7;
  return DateTime(now.year, now.month, now.day)
      .add(Duration(days: daysUntilSunday));
}

// A Wednesday; the upcoming Sunday is 2026-12-27, week 4 of December.
final _dec23 = DateTime(2026, 12, 23);

ScoreItem _item(String title, DateTime? date, {String? downloadUrl}) =>
    ScoreItem(
      id: title,
      title: title,
      subtitle: '',
      mood: '',
      date: date,
      downloadUrl: downloadUrl,
    );

Future<void> _pumpConti(
  WidgetTester tester, {
  List<ScoreItem> scores = const [],
  DateTime? now,
  double width = 800,
}) async {
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: ContiTab(scores: scores, now: () => now ?? _dec23),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _move(WidgetTester tester, String tooltip, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
  }
}

List<String> _shownTitles(WidgetTester tester) => tester
    .widgetList<ScoreRow>(find.byType(ScoreRow))
    .map((row) => row.item.title)
    .toList();

/// Labels such as "4주차"; row texts carry the month and do not match.
Finder _weekButtons() => find.textContaining(RegExp(r'^\d주차$'));

/// Day lines such as "12월 27일(일)".
Finder _dayLines() =>
    find.textContaining(RegExp(r'^\d+월 \d+일\([일월화수목금토]\)$'));

List<String> _dayTexts(WidgetTester tester) =>
    tester.widgetList<Text>(_dayLines()).map((t) => t.data!).toList();

BoxDecoration _weekDecoration(WidgetTester tester, String label) => tester
    .widget<Container>(
      find
          .ancestor(of: find.text(label), matching: find.byType(Container))
          .first,
    )
    .decoration! as BoxDecoration;

void _expectSelectedWeek(WidgetTester tester, String selected) {
  final labels =
      tester.widgetList<Text>(_weekButtons()).map((t) => t.data!).toList();
  expect(labels, contains(selected));
  for (final label in labels) {
    final on = label == selected;
    final style = tester.widget<Text>(find.text(label)).style!;
    expect(
      _weekDecoration(tester, label).color,
      on ? const Color(0x175E6AD2) : isNull,
      reason: label,
    );
    expect(
      style.color,
      on ? const Color(0xFF4A54B0) : const Color(0xFF46464E),
      reason: label,
    );
    expect(style.fontWeight, on ? FontWeight.w500 : FontWeight.w400);
    expect(style.fontSize, 13);
  }
}

void main() {
  // AC-10: with 40+ rows on the same date the conti order must survive.
  // Dart's List.sort reorders 40 equal keys (measured: n=40 -> order changed).
  testWidgets('AC-10 40 same-date rows (blanks mixed) keep input order',
      (tester) async {
    tester.view.physicalSize = const Size(800, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final date = _upcomingSunday(DateTime.now());
    final titles = [
      for (var i = 0; i < 40; i++) 't${i.toString().padLeft(2, '0')}',
    ];
    final scores = [
      for (var i = 0; i < titles.length; i++)
        ScoreItem(
          id: 'id-$i',
          title: titles[i],
          subtitle: '',
          mood: '',
          date: date,
          downloadUrl: i % 5 == 2 ? null : 'scores/$i.png',
        ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: ContiTab(scores: scores)),
      ),
    );
    await tester.pumpAndSettle();

    final shown = tester
        .widgetList<ScoreRow>(find.byType(ScoreRow))
        .map((row) => row.item.title)
        .toList();
    expect(shown, titles);
    // Every 5th row from index 2 is blank: 8 blanks.
    expect(find.text('악보 없음'), findsNWidgets(8));
  });

  for (final width in [360.0, 800.0]) {
    testWidgets('F-6 AC-3 month and five weeks fit without scrolling at $width',
        (tester) async {
      await _pumpConti(tester, width: width);
      expect(find.text('2026년 12월'), findsOneWidget);
      expect(_weekButtons(), findsNWidgets(4));

      await _move(tester, '다음 달');

      expect(_weekButtons(), findsNWidgets(5));
      expect(
        find.byWidgetPredicate(
          (w) => w is Scrollable && w.axis == Axis.horizontal,
        ),
        findsNothing,
      );
      final month = tester.getRect(find.text('2027년 1월'));
      expect(month.left, greaterThanOrEqualTo(20));
      expect(month.right, lessThanOrEqualTo(width - 20));

      final widths = <double>[];
      for (var i = 1; i <= 5; i++) {
        final button = tester.getRect(
          find
              .ancestor(of: find.text('$i주차'), matching: find.byType(InkWell))
              .first,
        );
        expect(button.left, greaterThanOrEqualTo(20));
        expect(button.right, lessThanOrEqualTo(width - 20));
        expect(button.height, 40);
        widths.add(button.width);
        // The label stays on one line inside its button.
        final label = tester.getRect(find.text('$i주차'));
        expect(label.height, lessThan(26));
        expect(label.width, lessThanOrEqualTo(button.width));
      }
      for (final w in widths) {
        expect(w, moreOrLessEquals(widths.first, epsilon: 0.01));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('F-6 AC-4 AC-5 AC-14 AC-16 months cross the year and filter by it',
      (tester) async {
    await _pumpConti(tester, scores: [
      _item('dec-2025', DateTime(2025, 12, 28)),
      _item('jan-2026', DateTime(2026, 1, 4)),
      _item('dec-2026', DateTime(2026, 12, 27)),
      // Before the first Sunday, so it belongs to December 2026 week 4.
      _item('new-year', DateTime(2027, 1, 1)),
      _item('jan-2027', DateTime(2027, 1, 3)),
      _item('no-date', null),
    ]);
    expect(find.text('2026년 12월'), findsOneWidget);
    expect(find.text('12월 콘티'), findsOneWidget);
    expect(_shownTitles(tester), ['dec-2026', 'new-year']);

    await _move(tester, '다음 달');
    expect(find.text('2027년 1월'), findsOneWidget);
    expect(find.text('1월 콘티'), findsOneWidget);
    expect(_shownTitles(tester), ['jan-2027']);

    await _move(tester, '앞 달');
    expect(find.text('2026년 12월'), findsOneWidget);
    expect(_shownTitles(tester), ['dec-2026', 'new-year']);

    await _move(tester, '앞 달', 11);
    expect(find.text('2026년 1월'), findsOneWidget);
    expect(_shownTitles(tester), ['jan-2026']);

    await _move(tester, '앞 달');
    expect(find.text('2025년 12월'), findsOneWidget);
    await tester.tap(find.text('4주차'));
    await tester.pumpAndSettle();
    _expectSelectedWeek(tester, '4주차');
    expect(_shownTitles(tester), ['dec-2025']);
  });

  testWidgets('F-6 AC-5 both arrows stay enabled years away', (tester) async {
    await _pumpConti(tester);

    void expectEnabled() {
      for (final icon in [
        Icons.chevron_left_rounded,
        Icons.chevron_right_rounded,
      ]) {
        final button = find.widgetWithIcon(IconButton, icon);
        expect(tester.widget<IconButton>(button).onPressed, isNotNull);
        expect(tester.getSize(button), const Size(44, 40));
      }
    }

    expectEnabled();
    await _move(tester, '다음 달', 25);
    expect(find.text('2029년 1월'), findsOneWidget);
    expectEnabled();
    await _move(tester, '앞 달', 50);
    expect(find.text('2024년 11월'), findsOneWidget);
    expectEnabled();
    // The names are tooltips only.
    expect(find.text('앞 달'), findsNothing);
    expect(find.text('다음 달'), findsNothing);
  });

  testWidgets('F-6 AC-15 week count follows the calendar of the chosen year',
      (tester) async {
    await _pumpConti(tester, now: DateTime(2026, 1, 7));
    expect(find.text('2026년 1월'), findsOneWidget);
    expect(_weekButtons(), findsNWidgets(4));

    await _move(tester, '다음 달', 12);
    expect(find.text('2027년 1월'), findsOneWidget);
    expect(_weekButtons(), findsNWidgets(5));
  });

  testWidgets('F-6 AC-6 week buttons carry no month', (tester) async {
    await _pumpConti(tester);

    for (var i = 1; i <= 4; i++) {
      expect(find.text('$i주차'), findsOneWidget);
    }
    expect(find.textContaining(RegExp(r'월 \d주차')), findsNothing);
  });

  testWidgets('F-6 AC-7 the upcoming Sunday picks the week only in its month',
      (tester) async {
    await _pumpConti(tester);
    _expectSelectedWeek(tester, '4주차');

    await _move(tester, '앞 달');
    _expectSelectedWeek(tester, '1주차');
    await _move(tester, '다음 달');
    _expectSelectedWeek(tester, '4주차');

    // The same month of another year is not the upcoming Sunday's month.
    await _move(tester, '다음 달', 12);
    expect(find.text('2027년 12월'), findsOneWidget);
    _expectSelectedWeek(tester, '1주차');
  });

  testWidgets('F-9 AC-8 opens on the next month when the first day is there',
      (tester) async {
    await _pumpConti(
      tester,
      now: DateTime(2026, 12, 31),
      scores: [
        _item('wed', DateTime(2026, 12, 30)),
        _item('sun', DateTime(2027, 1, 3)),
      ],
    );

    expect(find.text('2027년 1월'), findsOneWidget);
    _expectSelectedWeek(tester, '1주차');
    expect(_shownTitles(tester), ['sun']);
  });

  testWidgets('F-6 AC-8 AC-9 title, weeks and rows share one panel',
      (tester) async {
    await _pumpConti(tester, scores: [
      _item('a', DateTime(2026, 12, 27)),
      _item('b', DateTime(2026, 12, 27)),
    ]);

    expect(find.text('월별·주차별로 정리된 콘티를 확인하세요'), findsNothing);
    final panels = find.byType(Panel);
    expect(panels, findsNWidgets(2));
    final conti = panels.at(1);
    for (final inside in [
      find.text('12월 콘티'),
      find.text('1주차'),
      find.text('4주차'),
    ]) {
      expect(find.descendant(of: conti, matching: inside), findsOneWidget);
    }
    final rows = find.descendant(of: conti, matching: find.byType(ScoreRow));
    expect(rows, findsNWidgets(2));
    expect(
      find.descendant(of: conti, matching: find.byType(Divider)),
      findsOneWidget,
    );
    expect(tester.getSize(rows.first).height, 56);

    // FR-7: the month selector sits 16 above.
    expect(
      tester.getRect(conti).top - tester.getRect(panels.first).bottom,
      16,
    );
    // FR-8: tinted title area closed by a line.
    final header = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('12월 콘티'),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = header.decoration! as BoxDecoration;
    expect(decoration.color, const Color(0xFFF8F8F9));
    expect(
      decoration.border,
      const Border(bottom: BorderSide(color: Color(0x14000000))),
    );
  });

  testWidgets('F-6 AC-10 an empty week says so inside the conti panel',
      (tester) async {
    await _pumpConti(tester);

    expect(
      find.descendant(
        of: find.byType(Panel).at(1),
        matching: find.text('콘티가 없습니다'),
      ),
      findsOneWidget,
    );
    expect(find.byType(ScoreRow), findsNothing);
    expect(_dayLines(), findsNothing);
  });

  testWidgets('F-9 AC-5 AC-6 the week is split by day, earliest first',
      (tester) async {
    await _pumpConti(tester, scores: [
      _item('fri', DateTime(2027, 1, 1)),
      // The time does not reorder songs of one day.
      _item('wed-1', DateTime(2026, 12, 30, 19)),
      _item('sun-1', DateTime(2026, 12, 27)),
      _item('wed-2', DateTime(2026, 12, 30, 9)),
      _item('sun-2', DateTime(2026, 12, 27)),
      _item('next-sun', DateTime(2027, 1, 3)),
      _item('no-date', null),
    ]);

    expect(_dayTexts(tester), ['12월 27일(일)', '12월 30일(수)', '1월 1일(금)']);
    expect(_shownTitles(tester), ['sun-1', 'sun-2', 'wed-1', 'wed-2', 'fri']);
    // Each day line sits right above its own songs.
    final tops = [
      for (final text in [
        '12월 27일(일)',
        'sun-1',
        'sun-2',
        '12월 30일(수)',
        'wed-1',
        'wed-2',
        '1월 1일(금)',
        'fri',
      ])
        tester.getTopLeft(find.text(text)).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(find.textContaining(RegExp(r'월 \d주차')), findsNothing);
  });

  testWidgets('F-9 AC-6 a week with one day still has its day line',
      (tester) async {
    await _pumpConti(tester, scores: [_item('a', DateTime(2026, 12, 27))]);

    expect(_dayTexts(tester), ['12월 27일(일)']);
  });

  testWidgets('F-9 FR-1 FR-2 the day line is tinted and split by one line',
      (tester) async {
    await _pumpConti(tester, scores: [
      _item('sun', DateTime(2026, 12, 27)),
      _item('wed', DateTime(2026, 12, 30)),
    ]);

    Container box(String text) => tester.widget<Container>(
          find
              .ancestor(of: find.text(text), matching: find.byType(Container))
              .first,
        );
    final first = box('12월 27일(일)').decoration! as BoxDecoration;
    final second = box('12월 30일(수)').decoration! as BoxDecoration;
    expect(first.color, const Color(0xFFF8F8F9));
    // The title area above already ends in a line.
    expect(first.border, isNull);
    expect(second.color, const Color(0xFFF8F8F9));
    expect(
      second.border,
      const Border(top: BorderSide(color: Color(0x14000000))),
    );
    expect(
      box('12월 30일(수)').padding,
      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    );
    final style = tester.widget<Text>(find.text('12월 30일(수)')).style!;
    expect(style.fontSize, 13);
    expect(style.fontWeight, FontWeight.w500);
    expect(style.color, const Color(0xFF46464E));
  });

  testWidgets('F-9 AC-8 a weekday song opens its own week', (tester) async {
    // Friday 2027-01-01 belongs to week 4 of December.
    await _pumpConti(
      tester,
      now: DateTime(2026, 12, 31),
      scores: [
        _item('fri', DateTime(2027, 1, 1)),
        _item('sun', DateTime(2027, 1, 3)),
      ],
    );

    expect(find.text('2026년 12월'), findsOneWidget);
    _expectSelectedWeek(tester, '4주차');
    expect(_shownTitles(tester), ['fri']);
  });

  testWidgets('F-9 AC-9 only the month of the first day picks its week',
      (tester) async {
    await _pumpConti(
      tester,
      now: DateTime(2026, 12, 14),
      // Without this song the upcoming Sunday would pick week 3.
      scores: [_item('wed', DateTime(2026, 12, 16))],
    );
    _expectSelectedWeek(tester, '2주차');

    await _move(tester, '다음 달');
    _expectSelectedWeek(tester, '1주차');
    await _move(tester, '앞 달');
    _expectSelectedWeek(tester, '2주차');
    await _move(tester, '앞 달');
    _expectSelectedWeek(tester, '1주차');
  });

  group('F-9 US-3 pager', () {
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

    final scores = [
      _item('sun-1', DateTime(2026, 12, 27), downloadUrl: 'scores/1.png'),
      _item('sun-2', DateTime(2026, 12, 27), downloadUrl: 'scores/2.png'),
      _item('wed-blank', DateTime(2026, 12, 30)),
      _item('wed-2', DateTime(2026, 12, 30), downloadUrl: 'scores/3.png'),
    ];

    for (final (tapped, titles, index) in [
      ('sun-2', ['sun-1', 'sun-2'], 1),
      ('wed-2', ['wed-blank', 'wed-2'], 1),
    ]) {
      testWidgets('AC-11 AC-12 opening $tapped turns through its day only',
          (tester) async {
        await _pumpConti(tester, scores: scores);
        await tester.tap(find.text(tapped));
        await tester.pumpAndSettle();

        final pager =
            tester.widget<ScorePagerScreen>(find.byType(ScorePagerScreen));
        expect(pager.items.map((e) => e.title).toList(), titles);
        expect(pager.initialIndex, index);
      });
    }

    testWidgets('AC-12 a blank row opens nothing', (tester) async {
      await _pumpConti(tester, scores: scores);
      await tester.tap(find.text('wed-blank'));
      await tester.pumpAndSettle();

      expect(find.byType(ScorePagerScreen), findsNothing);
    });
  });

  for (final width in [360.0, 800.0]) {
    testWidgets('F-9 AC-14 day lines and a long title fit at $width',
        (tester) async {
      final title = List.filled(12, '아주 긴 찬양 제목').join(' ');
      await _pumpConti(tester, width: width, scores: [
        _item('sun', DateTime(2026, 12, 27)),
        _item(title, DateTime(2026, 12, 30)),
      ]);

      expect(tester.takeException(), isNull);
      for (final text in ['12월 30일(수)', title]) {
        final rect = tester.getRect(find.text(text));
        expect(rect.left, greaterThanOrEqualTo(20));
        expect(rect.right, lessThanOrEqualTo(width - 20));
      }
      expect(tester.widget<Text>(find.text(title)).maxLines, isNull);
    });
  }

  testWidgets('A11 week buttons grow with the text size', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpConti(tester, width: 360);

    for (var i = 1; i <= 4; i++) {
      final label = find.text('$i주차');
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: label, matching: find.byType(RichText)),
      );
      // The height the text needs at the width it was given.
      final needed = paragraph.getMaxIntrinsicHeight(paragraph.size.width);
      final button = tester.getRect(
        find.ancestor(of: label, matching: find.byType(InkWell)).first,
      );
      expect(button.height, greaterThanOrEqualTo(needed));
      expect(paragraph.size.height, needed);
    }
    expect(tester.takeException(), isNull);
  });
}
