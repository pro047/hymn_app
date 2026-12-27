import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../models/score_item.dart';
import '../utils/date_utils.dart';

class ScoreImageCacheService {
  static const int _warmupLimit = 40;

  /// The url without its query. Every list load signs the same object again,
  /// and the server never writes a new image under an old object key.
  static String cacheKeyOf(String url) => url.split('?').first;

  /// Network image URLs of the non-blank items: from the first day to show on,
  /// then the past days, latest first. Undated items come last.
  static List<String> urlsToPrefetch(
    Iterable<ScoreItem> items, {
    DateTime? now,
  }) {
    final first = HymnDateUtils.firstDayToShow(
      items.map((item) => item.date),
      now ?? DateTime.now(),
    );
    final coming = <ScoreItem>[];
    final past = <DateTime, List<ScoreItem>>{};
    final undated = <ScoreItem>[];
    for (final item in sortScoresByDate(items)) {
      if (item.date == null) {
        undated.add(item);
        continue;
      }
      final day = HymnDateUtils.dayOf(item.date!);
      if (day.isBefore(first)) {
        past.putIfAbsent(day, () => []).add(item);
      } else {
        coming.add(item);
      }
    }
    final ordered = [
      ...coming,
      for (final day in past.values.toList().reversed) ...day,
      ...undated,
    ];
    return [
      for (final url in ordered.map((item) => item.imageUrl))
        if (url != null &&
            (url.startsWith('http://') || url.startsWith('https://')))
          url,
    ];
  }

  static Future<void> prefetchUrls(
    Iterable<String> urls, {
    BaseCacheManager? cacheManager,
  }) async {
    final manager = cacheManager ?? DefaultCacheManager();
    final seen = <String>{};

    for (final url in urls) {
      final key = cacheKeyOf(url);
      if (url.isEmpty || !seen.add(key)) {
        continue;
      }
      if (seen.length > _warmupLimit) {
        break;
      }

      try {
        await manager.getSingleFile(url, key: key);
      } catch (error) {
        // The url and the error text can carry a signed url.
        debugPrint('Score image prefetch failed: ${error.runtimeType}');
      }
    }
  }
}
