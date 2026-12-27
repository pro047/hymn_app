import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../services/score_image_cache_service.dart';

class ScoreCachedImage extends StatelessWidget {
  final String imageUrl;
  final BoxFit fit;
  final double? width;
  final double? height;

  /// Shown when the image cannot be loaded.
  final Widget error;

  const ScoreCachedImage({
    super.key,
    required this.imageUrl,
    this.fit = BoxFit.contain,
    this.width,
    this.height,
    this.error = const Center(child: Text('이미지 로딩 실패')),
  });

  @override
  Widget build(BuildContext context) {
    if (!_isNetworkUrl(imageUrl)) {
      return Image.asset(
        imageUrl,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stackTrace) {
          debugPrint('Score image load failed: $imageUrl');
          debugPrint('Error: $error');
          return this.error;
        },
      );
    }

    return CachedNetworkImage(
      // A new signature keeps the cache key, so a failed image would not try
      // the new url without this.
      key: ValueKey(imageUrl),
      imageUrl: imageUrl,
      cacheKey: ScoreImageCacheService.cacheKeyOf(imageUrl),
      width: width,
      height: height,
      fit: fit,
      placeholder: (context, _) =>
          const Center(child: CircularProgressIndicator()),
      errorWidget: (context, url, error) {
        // The url and the error text can carry a signed url.
        debugPrint('Score image load failed: ${error.runtimeType}');
        return this.error;
      },
    );
  }

  bool _isNetworkUrl(String value) {
    return value.startsWith('http://') || value.startsWith('https://');
  }
}
