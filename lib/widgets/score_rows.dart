import 'package:flutter/material.dart';
import '../models/score_item.dart';
import '../screens/score_pager_screen.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import 'score_row.dart';

/// Score rows split by lines, or the empty message. Placed inside a Panel.
class ScoreRows extends StatelessWidget {
  final List<ScoreItem> items;

  const ScoreRows({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Text(
          '이번 주 콘티가 없습니다',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0)
            const Divider(height: 1, thickness: 1, color: AppColors.line),
          ScoreRow(
            item: _withWeekLabel(items[i]),
            onTap: () => _openPager(context, items[i]),
          ),
        ],
      ],
    );
  }

  void _openPager(BuildContext context, ScoreItem item) {
    final initialIndex = items.indexWhere((x) => x.id == item.id);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScorePagerScreen(
          items: items,
          initialIndex: initialIndex < 0 ? 0 : initialIndex,
        ),
      ),
    );
  }

  ScoreItem _withWeekLabel(ScoreItem item) {
    if (item.date == null) {
      return item;
    }
    return ScoreItem(
      id: item.id,
      title: item.title,
      subtitle: HymnDateUtils.monthWeekLabel(item.date!),
      mood: item.mood,
      date: item.date,
      fileUri: item.fileUri,
      fileUrl: item.fileUrl,
      downloadUrl: item.downloadUrl,
    );
  }
}
