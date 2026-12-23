import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/screens/conti_tab.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/panel.dart';
import 'package:hymn_app/widgets/score_row.dart';

// Same rule as ContiTab._upcomingSunday (lib/screens/conti_tab.dart:161-168).
DateTime _upcomingSunday(DateTime now) {
  final daysUntilSunday = (7 - (now.weekday % 7)) % 7;
  return DateTime(now.year, now.month, now.day)
      .add(Duration(days: daysUntilSunday));
}

DateTime _firstSundayOfMonth(int year, int month) {
  final firstDay = DateTime(year, month, 1);
  final offset = (7 - (firstDay.weekday % 7)) % 7;
  return firstDay.add(Duration(days: offset));
}

/// A Sunday inside the week ContiTab selects on open: the upcoming Sunday
/// when it falls in this month, otherwise week 1 of this month
/// (ContiTab._defaultWeekIndex, lib/screens/conti_tab.dart:151-159).
DateTime _selectedWeekSunday(DateTime now) {
  final upcoming = _upcomingSunday(now);
  if (upcoming.month == now.month) return upcoming;
  return _firstSundayOfMonth(now.year, now.month);
}

// A Wednesday; the upcoming Sunday is 2026-12-27, week 4 of December.
final _dec23 = DateTime(2026, 12, 23);

ScoreItem _item(String title, DateTime? date) => ScoreItem(
      id: title,
      title: title,
      subtitle: '',
      mood: '',
      date: date,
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

    final date = _selectedWeekSunday(DateTime.now());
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

  testWidgets('F-6 AC-7 opens on this month even if the Sunday is in the next',
      (tester) async {
    await _pumpConti(tester, now: DateTime(2026, 12, 30));

    expect(find.text('2026년 12월'), findsOneWidget);
    _expectSelectedWeek(tester, '1주차');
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
        matching: find.text('이번 주 콘티가 없습니다'),
      ),
      findsOneWidget,
    );
    expect(find.byType(ScoreRow), findsNothing);
  });
}
