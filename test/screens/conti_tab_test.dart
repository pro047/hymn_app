import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/screens/conti_tab.dart';
import 'package:hymn_app/theme/app_theme.dart';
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
}
