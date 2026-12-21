import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';

ScoreItem _item(
  String id, {
  DateTime? date,
  String? downloadUrl,
  String? fileUrl,
}) =>
    ScoreItem(
      id: id,
      title: id,
      subtitle: '',
      mood: '',
      date: date,
      downloadUrl: downloadUrl,
      fileUrl: fileUrl,
    );

void main() {
  // AC-10 / FR-5: a blank slot is one whose download_url and file_url are
  // both null or empty (probe/null_coalesce.out, 6 cases).
  group('AC-10 imageUrl / isBlank', () {
    final cases = <(String?, String?, String?)>[
      (null, null, null),
      ('', null, null),
      (null, '', null),
      ('', '', null),
      ('', 'https://x/f.png', 'https://x/f.png'),
      ('https://x/d.png', null, 'https://x/d.png'),
      ('https://x/d.png', 'https://x/f.png', 'https://x/d.png'),
      (null, 'https://x/f.png', 'https://x/f.png'),
    ];

    for (final (download, file, expected) in cases) {
      test('download=$download file=$file -> imageUrl=$expected', () {
        final item = _item('x', downloadUrl: download, fileUrl: file);
        expect(item.imageUrl, expected);
        expect(item.isBlank, expected == null);
      });
    }

    test('fromJson with null urls is blank', () {
      final item = ScoreItem.fromJson({
        'id': 's1',
        'title': 'Blank',
        'week_of': '2026-12-20',
        'file_uri': null,
        'file_url': null,
        'download_url': null,
      });
      expect(item.isBlank, isTrue);
      expect(item.imageUrl, isNull);
    });

    test('fromJson keeps file_url when download_url is empty', () {
      final item = ScoreItem.fromJson({
        'id': 's1',
        'title': 'Legacy',
        'download_url': '',
        'file_url': 'https://x/f.png',
      });
      expect(item.isBlank, isFalse);
      expect(item.imageUrl, 'https://x/f.png');
    });
  });

  // AC-10: list order must follow the server's conti order. Dart's
  // List.sort reorders equal keys above 32 elements
  // (probe/sort_server_order.out, probe/sort_stability.out).
  group('AC-10 sortScoresByDate', () {
    test('server order (5 Sundays x 8 songs = 40) is kept as-is', () {
      // March 2026 has five Sundays: 1, 8, 15, 22, 29.
      final sundays = [1, 8, 15, 22, 29];
      final input = [
        for (final day in sundays)
          for (var order = 0; order < 8; order++)
            _item(
              'd$day-o$order',
              date: DateTime(2026, 3, day),
              downloadUrl: order == 3 ? null : 'scores/$day-$order.png',
            ),
      ];

      final sorted = sortScoresByDate(input);

      expect(sorted.map((e) => e.id).toList(), input.map((e) => e.id).toList());
    });

    test('40 rows on the same date keep their input order', () {
      final input = [
        for (var i = 0; i < 40; i++)
          _item('t${i.toString().padLeft(2, '0')}', date: DateTime(2026, 12, 20)),
      ];

      final sorted = sortScoresByDate(input);

      expect(sorted.map((e) => e.id).toList(), input.map((e) => e.id).toList());
    });

    test('60 rows with mixed dates: by date, equal dates in input order', () {
      final dates = [
        DateTime(2026, 3, 22),
        DateTime(2026, 3, 1),
        DateTime(2026, 3, 15),
        DateTime(2026, 3, 8),
        DateTime(2026, 3, 29),
      ];
      final input = [
        for (var i = 0; i < 60; i++)
          _item('r$i', date: dates[(i * 7) % dates.length]),
      ];

      final sorted = sortScoresByDate(input);

      final ascending = [...dates]..sort();
      final expected = [
        for (final d in ascending)
          for (final item in input)
            if (item.date == d) item.id,
      ];
      expect(sorted.map((e) => e.id).toList(), expected);
    });

    test('a null date sorts first, nulls keep their order', () {
      final input = [
        _item('b', date: DateTime(2026, 3, 8)),
        _item('n1'),
        _item('a', date: DateTime(2026, 3, 1)),
        _item('n2'),
      ];

      final sorted = sortScoresByDate(input);

      expect(sorted.map((e) => e.id).toList(), ['n1', 'n2', 'a', 'b']);
    });

    test('an empty input gives an empty list', () {
      expect(sortScoresByDate(const <ScoreItem>[]), isEmpty);
    });

    test('accepts a lazy Iterable and leaves the source untouched', () {
      final source = [
        _item('b', date: DateTime(2026, 3, 8)),
        _item('a', date: DateTime(2026, 3, 1)),
      ];

      final sorted = sortScoresByDate(source.where((_) => true));

      expect(sorted.map((e) => e.id).toList(), ['a', 'b']);
      expect(source.map((e) => e.id).toList(), ['b', 'a']);
    });
  });
}
