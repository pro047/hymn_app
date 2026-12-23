import 'package:flutter/material.dart';
import '../models/score_item.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/panel.dart';
import '../widgets/score_rows.dart';

class ContiTab extends StatefulWidget {
  final List<ScoreItem> scores;
  final Future<void> Function()? onRefresh;

  /// Clock, replaced in tests.
  final DateTime Function() now;

  const ContiTab({
    super.key,
    required this.scores,
    this.onRefresh,
    this.now = DateTime.now,
  });

  @override
  State<ContiTab> createState() => _ContiTabState();
}

class _ContiTabState extends State<ContiTab> {
  /// First day of the selected month.
  late DateTime _month;
  late int _selectedWeekIndex;

  @override
  void initState() {
    super.initState();
    final now = widget.now();
    _selectMonth(now.year, now.month);
  }

  /// [month] may be 0 or 13; DateTime rolls it over to the adjacent year.
  void _selectMonth(int year, int month) {
    _month = DateTime(year, month);
    _selectedWeekIndex = _defaultWeekIndex(_month);
  }

  void _moveMonth(int delta) =>
      setState(() => _selectMonth(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final selectedWeek = MonthWeek(
      year: _month.year,
      month: _month.month,
      week: _selectedWeekIndex + 1,
    );
    final items = sortScoresByDate(
      widget.scores.where(
        (item) =>
            item.date != null &&
            HymnDateUtils.monthWeek(item.date!) == selectedWeek,
      ),
    );

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: widget.onRefresh ?? () async {},
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Text('콘티', style: textTheme.headlineLarge),
            const SizedBox(height: 16),
            _MonthSelector(month: _month, onMove: _moveMonth),
            const SizedBox(height: 16),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ContiHeader(
                    title: '${_month.month}월 콘티',
                    weekCount: HymnDateUtils.weekCountInMonth(
                      _month.year,
                      _month.month,
                    ),
                    selectedIndex: _selectedWeekIndex,
                    onSelected: (index) =>
                        setState(() => _selectedWeekIndex = index),
                  ),
                  ScoreRows(items: items),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _defaultWeekIndex(DateTime month) {
    final upcomingSunday = _upcomingSunday(widget.now());
    if (upcomingSunday.year == month.year &&
        upcomingSunday.month == month.month) {
      return HymnDateUtils.weekOfMonthSundayStart(upcomingSunday) - 1;
    }
    return 0;
  }

  DateTime _upcomingSunday(DateTime date) {
    final daysUntilSunday = (7 - (date.weekday % 7)) % 7;
    return DateTime(
      date.year,
      date.month,
      date.day,
    ).add(Duration(days: daysUntilSunday));
  }
}

class _MonthSelector extends StatelessWidget {
  final DateTime month;
  final ValueChanged<int> onMove;

  const _MonthSelector({required this.month, required this.onMove});

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            _arrow('앞 달', Icons.chevron_left_rounded, -1),
            Expanded(
              child: Text(
                '${month.year}년 ${month.month}월',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            _arrow('다음 달', Icons.chevron_right_rounded, 1),
          ],
        ),
      ),
    );
  }

  Widget _arrow(String tooltip, IconData icon, int delta) {
    return SizedBox(
      width: 44,
      height: 40,
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.control),
        ),
        icon: Icon(icon, color: AppColors.inkSub),
        onPressed: () => onMove(delta),
      ),
    );
  }
}

class _ContiHeader extends StatelessWidget {
  final String title;
  final int weekCount;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const _ContiHeader({
    required this.title,
    required this.weekCount,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      decoration: const BoxDecoration(
        color: AppColors.cardTint,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      // The tint would hide ink painted on the panel's Material.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(title, style: Theme.of(context).textTheme.titleMedium),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  for (var i = 0; i < weekCount; i++)
                    Expanded(
                      child: _WeekButton(
                        label: '${i + 1}주차',
                        isActive: i == selectedIndex,
                        onTap: () => onSelected(i),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekButton extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _WeekButton({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.control,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? AppColors.selected : null,
          borderRadius: AppRadius.control,
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isActive ? AppColors.accentInk : AppColors.inkSub,
                fontWeight: isActive ? FontWeight.w500 : FontWeight.w400,
              ),
        ),
      ),
    );
  }
}
