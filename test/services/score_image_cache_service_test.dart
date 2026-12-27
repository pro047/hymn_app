import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/services/score_image_cache_service.dart';
import 'package:hymn_app/widgets/score_cached_image.dart';

ScoreItem _item(
  String id, {
  String? downloadUrl,
  String? fileUrl,
  DateTime? date,
}) =>
    ScoreItem(
      id: id,
      date: date,
      title: id,
      subtitle: '',
      mood: '',
      downloadUrl: downloadUrl,
      fileUrl: fileUrl,
    );

/// Records what is fetched, by method, url and key.
class _RecordingCacheManager implements BaseCacheManager {
  final List<(String, String?)> fetched = [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    fetched.add((
      invocation.positionalArguments.first as String,
      invocation.namedArguments[#key] as String?,
    ));
    throw Exception('offline');
  }
}

void main() {
  // AC-13: blank slots are never prefetched.
  group('AC-13 urlsToPrefetch', () {
    test('keeps http(s) image urls of non-blank rows in input order', () {
      final items = [
        _item('normal', downloadUrl: 'https://x/a.png'),
        _item('blank'),
        _item('fileOnly', fileUrl: 'http://x/c.png'),
        _item('asset', downloadUrl: 'scores/d.png'),
      ];

      expect(
        ScoreImageCacheService.urlsToPrefetch(items),
        ['https://x/a.png', 'http://x/c.png'],
      );
    });

    test('empty download_url falls back to file_url', () {
      final items = [
        _item('legacy', downloadUrl: '', fileUrl: 'https://x/f.png'),
      ];

      expect(
        ScoreImageCacheService.urlsToPrefetch(items),
        ['https://x/f.png'],
      );
    });

    test('blank rows with empty strings give nothing', () {
      final items = [
        _item('b1', downloadUrl: '', fileUrl: ''),
        _item('b2', downloadUrl: '', fileUrl: null),
        _item('b3', downloadUrl: null, fileUrl: ''),
      ];

      expect(ScoreImageCacheService.urlsToPrefetch(items), isEmpty);
    });

    test('an empty list gives nothing', () {
      expect(
        ScoreImageCacheService.urlsToPrefetch(const <ScoreItem>[]),
        isEmpty,
      );
    });
  });

  test('A4 the coming services go first, then the past ones, latest first', () {
    ScoreItem on(int month, int day, [String suffix = '']) => _item(
          '$month-$day$suffix',
          downloadUrl: 'https://x/$month-$day$suffix.png',
          date: DateTime(2026, month, day),
        );
    final items = [
      on(1, 4),
      on(12, 20),
      on(12, 27, 'a'),
      on(12, 30),
      _item('undated', downloadUrl: 'https://x/undated.png'),
      on(12, 23),
      on(12, 27, 'b'),
    ];

    expect(
      ScoreImageCacheService.urlsToPrefetch(items,
          now: DateTime(2026, 12, 24, 10)),
      [
        for (final name in [
          '12-27a',
          '12-27b',
          '12-30',
          '12-23',
          '12-20',
          '1-4',
          'undated',
        ])
          'https://x/$name.png',
      ],
    );
  });

  testWidgets('A5 prefetch and display share a key without the signature',
      (tester) async {
    const first = 'https://s3.test/scores/t1/a.png?sig=1';
    const second = 'https://s3.test/scores/t1/a.png?sig=2';
    const key = 'https://s3.test/scores/t1/a.png';

    final manager = _RecordingCacheManager();
    await ScoreImageCacheService.prefetchUrls([first, second],
        cacheManager: manager);
    expect(manager.fetched, [(first, key)]);

    late BuildContext context;
    await tester.pumpWidget(Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }));
    final image = const ScoreCachedImage(imageUrl: second).build(context)
        as CachedNetworkImage;
    expect(image.cacheKey, key);
  });

  test('A4 at most 40 images are fetched', () async {
    final manager = _RecordingCacheManager();
    await ScoreImageCacheService.prefetchUrls(
      [for (var i = 0; i < 50; i++) 'https://x/$i.png'],
      cacheManager: manager,
    );
    expect(manager.fetched, hasLength(40));
  });
}
