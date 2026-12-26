import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/utils/date_utils.dart';

void main() {
  group('F-9 AC-1 firstDayToShow', () {
    final dec25 = DateTime(2026, 12, 25);
    final dec27 = DateTime(2026, 12, 27);
    final dec30 = DateTime(2026, 12, 30);
    final jan3 = DateTime(2027, 1, 3);

    for (final (today, dates, expected) in [
      (DateTime(2026, 12, 28), [dec27, dec30, jan3], dec30),
      (DateTime(2026, 12, 30), [dec27, dec30, jan3], dec30),
      (DateTime(2026, 12, 31), [dec30, jan3], jan3),
      (DateTime(2026, 12, 1), [dec25], DateTime(2026, 12, 6)),
      (DateTime(2026, 12, 28), <DateTime>[], jan3),
      // A Sunday is its own upcoming Sunday.
      (DateTime(2026, 12, 27), [dec30], dec27),
    ]) {
      test('$today with $dates', () {
        expect(HymnDateUtils.firstDayToShow(dates, today), expected);
      });
    }

    test('times are ignored, input order and null dates do not matter', () {
      expect(
        HymnDateUtils.firstDayToShow(
          [jan3, null, DateTime(2026, 12, 30, 9)],
          DateTime(2026, 12, 30, 23, 59),
        ),
        dec30,
      );
    });
  });

  test('F-9 FR-4 dayLabel uses one letter per weekday and no year', () {
    expect(
      [
        for (var day = 27; day <= 33; day++)
          HymnDateUtils.dayLabel(DateTime(2026, 12, day)),
      ],
      [
        '12월 27일(일)',
        '12월 28일(월)',
        '12월 29일(화)',
        '12월 30일(수)',
        '12월 31일(목)',
        '1월 1일(금)',
        '1월 2일(토)',
      ],
    );
  });
}
