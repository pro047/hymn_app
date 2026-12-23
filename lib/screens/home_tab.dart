import 'package:flutter/material.dart';
import '../models/score_item.dart';
import '../utils/date_utils.dart';
import '../widgets/panel.dart';
import '../widgets/score_rows.dart';

class HomeTab extends StatelessWidget {
  final List<ScoreItem> scores;
  final Future<void> Function()? onRefresh;

  const HomeTab({super.key, required this.scores, this.onRefresh});

  List<ScoreItem> _filterWeeklyScores(DateTime now) {
    final nextSundayWeek = HymnDateUtils.monthWeek(_upcomingSunday(now));
    return scores.where((item) {
      if (item.date == null) {
        return false;
      }
      final itemWeek = HymnDateUtils.monthWeek(item.date!);
      return itemWeek == nextSundayWeek;
    }).toList();
  }

  DateTime _upcomingSunday(DateTime date) {
    final daysUntilSunday = (7 - (date.weekday % 7)) % 7;
    return DateTime(
      date.year,
      date.month,
      date.day,
    ).add(Duration(days: daysUntilSunday));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final weeklyScores = _filterWeeklyScores(DateTime.now());
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: onRefresh ?? () async {},
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Text('이번 주', style: textTheme.headlineLarge),
            const SizedBox(height: 16),
            Text('이번 주 악보', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            Panel(child: ScoreRows(items: weeklyScores)),
          ],
        ),
      ),
    );
  }
}
