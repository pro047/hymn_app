import 'package:flutter/material.dart';
import '../models/score_item.dart';
import '../screens/score_pager_screen.dart';
import '../theme/app_theme.dart';
import 'score_row.dart';

/// Score rows split by lines, or the empty message. Placed inside a Panel.
/// The pager turns through [items] only, so pass the songs of one day.
class ScoreRows extends StatelessWidget {
  final List<ScoreItem> items;

  /// Loads the list again for new image urls. Null when that failed.
  final Future<List<ScoreItem>?> Function()? onReload;

  const ScoreRows({super.key, required this.items, this.onReload});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Text(
          '콘티가 없습니다',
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
            item: items[i],
            onTap: () => _openPager(context, items[i]),
          ),
        ],
      ],
    );
  }

  void _openPager(BuildContext context, ScoreItem item) {
    final initialIndex = items.indexWhere((x) => x.id == item.id);
    Navigator.of(context).push(
      ScorePagerRoute(
        items: items,
        initialIndex: initialIndex < 0 ? 0 : initialIndex,
        onReload: onReload,
      ),
    );
  }
}
