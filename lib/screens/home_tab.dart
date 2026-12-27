import 'package:flutter/material.dart';
import '../models/score_item.dart';
import '../utils/date_utils.dart';
import '../widgets/panel.dart';
import '../widgets/score_rows.dart';

class HomeTab extends StatelessWidget {
  final List<ScoreItem> scores;
  /// Loads the list again. Null when that failed.
  final Future<List<ScoreItem>?> Function()? onRefresh;

  /// Clock, replaced in tests.
  final DateTime Function() now;

  const HomeTab({
    super.key,
    required this.scores,
    this.onRefresh,
    this.now = DateTime.now,
  });

  @override
  Widget build(BuildContext context) {
    final day = HymnDateUtils.firstDayToShow(
      scores.map((item) => item.date),
      now(),
    );
    final items = [
      for (final item in scores)
        if (item.date != null && HymnDateUtils.dayOf(item.date!) == day) item,
    ];
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: onRefresh ?? () async {},
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              HymnDateUtils.dayLabel(day),
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 16),
            Panel(child: ScoreRows(items: items, onReload: onRefresh)),
          ],
        ),
      ),
    );
  }
}
