import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../models/score_item.dart';

class ScoreImageCacheService {
  static const int _warmupLimit = 40;

  /// Network image URLs of the non-blank items, in input order.
  static List<String> urlsToPrefetch(Iterable<ScoreItem> items) {
    return [
      for (final url in items.map((item) => item.imageUrl))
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
      if (url.isEmpty || !seen.add(url)) {
        continue;
      }
      if (seen.length > _warmupLimit) {
        break;
      }

      try {
        await manager.downloadFile(url, force: false);
      } catch (error) {
        // The url and the error text can carry a signed url.
        debugPrint('Score image prefetch failed: ${error.runtimeType}');
      }
    }
  }
}
