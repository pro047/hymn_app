import 'package:flutter/material.dart';
import '../models/score_item.dart';
import '../theme/app_theme.dart';
import 'score_cached_image.dart';

const String blankScoreLabel = '악보 없음';

class ScoreRow extends StatelessWidget {
  final ScoreItem item;
  final VoidCallback? onTap;

  const ScoreRow({super.key, required this.item, this.onTap});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final imageUrl = item.imageUrl;
    final hasSubtitle = item.subtitle.isNotEmpty;
    return InkWell(
      onTap: item.isBlank ? null : onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppColors.cardTint,
                  borderRadius: AppRadius.small,
                ),
                // In front, so the image does not cover the outline.
                foregroundDecoration: BoxDecoration(
                  borderRadius: AppRadius.small,
                  border: Border.all(color: AppColors.lineStrong),
                ),
                clipBehavior: Clip.antiAlias,
                child: imageUrl != null
                    ? Hero(
                        tag: 'score-${item.id}',
                        transitionOnUserGestures: true,
                        child: ScoreCachedImage(
                          imageUrl: imageUrl,
                          fit: BoxFit.cover,
                          error: const Icon(
                            Icons.broken_image_outlined,
                            color: AppColors.faint,
                          ),
                        ),
                      )
                    : const Icon(
                        Icons.music_off_rounded,
                        color: AppColors.faint,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title, style: textTheme.titleMedium),
                    if (hasSubtitle || item.isBlank) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        children: [
                          if (hasSubtitle)
                            Text(item.subtitle, style: textTheme.bodySmall),
                          if (hasSubtitle && item.isBlank)
                            Text(' · ', style: textTheme.bodySmall),
                          if (item.isBlank)
                            Text(blankScoreLabel, style: textTheme.bodySmall),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (item.mood.isNotEmpty) ...[
                const SizedBox(width: 12),
                Text(item.mood, style: textTheme.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
