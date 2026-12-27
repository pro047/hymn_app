import 'package:flutter/material.dart';
import '../models/score_item.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/panel.dart';
import '../widgets/score_rows.dart';

class ContiTab extends StatefulWidget {
  final List<ScoreItem> scores;
  /// Loads the list again. Null when that failed.
  final Future<List<ScoreItem>?> Function()? onRefresh;

  /// Clock, replaced in tests.
  final DateTime Function() now;

  /// The week to open on, instead of the week of the day to show first.
  final MonthWeek? initialWeek;

  /// Called when the user moves to another month or week.
  final ValueChanged<MonthWeek>? onWeekChanged;

  const ContiTab({
    super.key,
    required this.scores,
    this.onRefresh,
    this.now = DateTime.now,
    this.initialWeek,
    this.onWeekChanged,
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
    final first = widget.initialWeek ?? _firstWeek();
    _month = DateTime(first.year, first.month);
    _selectedWeekIndex = first.week - 1;
  }

  MonthWeek get _selectedWeek => MonthWeek(
        year: _month.year,
        month: _month.month,
        week: _selectedWeekIndex + 1,
      );

  /// [month] may be 0 or 13; DateTime rolls it over to the adjacent year.
  void _selectMonth(int year, int month) {
    _month = DateTime(year, month);
    _selectedWeekIndex = _defaultWeekIndex(_month);
  }

  void _moveMonth(int delta) {
    setState(() => _selectMonth(_month.year, _month.month + delta));
    widget.onWeekChanged?.call(_selectedWeek);
  }

  void _selectWeek(int index) {
    setState(() => _selectedWeekIndex = index);
    widget.onWeekChanged?.call(_selectedWeek);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final days = _itemsByDay(_selectedWeek).entries.toList();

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
                    onSelected: _selectWeek,
                  ),
                  if (days.isEmpty) const ScoreRows(items: []),
                  for (var i = 0; i < days.length; i++) ...[
                    // The header above the first day already ends in a line.
                    _DayLine(day: days[i].key, hasTopLine: i > 0),
                    ScoreRows(items: days[i].value, onReload: widget.onRefresh),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Songs of [week] by calendar day, earliest first.
  Map<DateTime, List<ScoreItem>> _itemsByDay(MonthWeek week) {
    final byDay = <DateTime, List<ScoreItem>>{};
    for (final item in sortScoresByDate(widget.scores)) {
      if (item.date == null) continue;
      final day = HymnDateUtils.dayOf(item.date!);
      if (HymnDateUtils.monthWeek(day) != week) continue;
      byDay.putIfAbsent(day, () => []).add(item);
    }
    return byDay;
  }

  /// The week of the day to show first.
  MonthWeek _firstWeek() => HymnDateUtils.monthWeek(
        HymnDateUtils.firstDayToShow(
          widget.scores.map((item) => item.date),
          widget.now(),
        ),
      );

  int _defaultWeekIndex(DateTime month) {
    final first = _firstWeek();
    return first.year == month.year && first.month == month.month
        ? first.week - 1
        : 0;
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

class _DayLine extends StatelessWidget {
  final DateTime day;
  final bool hasTopLine;

  const _DayLine({required this.day, required this.hasTopLine});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.cardTint,
        border: hasTopLine
            ? const Border(top: BorderSide(color: AppColors.line))
            : null,
      ),
      child: Text(
        HymnDateUtils.dayLabel(day),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.inkSub,
              fontWeight: FontWeight.w500,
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
        constraints: const BoxConstraints(minHeight: 40),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? AppColors.selected : null,
          borderRadius: AppRadius.control,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isActive ? AppColors.accentInk : AppColors.inkSub,
                fontWeight: isActive ? FontWeight.w500 : FontWeight.w400,
              ),
        ),
      ),
    );
  }
}
