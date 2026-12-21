import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/services/score_image_cache_service.dart';

ScoreItem _item(String id, {String? downloadUrl, String? fileUrl}) => ScoreItem(
      id: id,
      title: id,
      subtitle: '',
      mood: '',
      downloadUrl: downloadUrl,
      fileUrl: fileUrl,
    );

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
}
