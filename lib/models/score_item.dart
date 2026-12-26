import '../utils/date_utils.dart';

class ScoreItem {
  final String id;
  final String title;
  final String subtitle;
  final String mood;
  final DateTime? date;
  final String? fileUri;
  final String? fileUrl;
  final String? downloadUrl;

  const ScoreItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.mood,
    this.date,
    this.fileUri,
    this.fileUrl,
    this.downloadUrl,
  });

  /// First non-empty of [downloadUrl] and [fileUrl], or null.
  String? get imageUrl {
    for (final url in [downloadUrl, fileUrl]) {
      if (url != null && url.isNotEmpty) return url;
    }
    return null;
  }

  /// A conti slot with no score image.
  bool get isBlank => imageUrl == null;

  factory ScoreItem.fromJson(Map<String, dynamic> json) {
    final dateValue = json['week_of'] ?? json['date'] ?? json['day'];
    DateTime? parsedDate;
    if (dateValue is String) {
      parsedDate = DateTime.tryParse(dateValue);
    }
    String stringValue(dynamic value) {
      if (value == null) {
        return '';
      }
      return value.toString();
    }

    String stringValueWithFallback(dynamic value, String fallback) {
      final result = stringValue(value);
      return result.isEmpty ? fallback : result;
    }

    return ScoreItem(
      id: stringValueWithFallback(json['id'] ?? json['score_id'], ''),
      title: stringValueWithFallback(json['title'] ?? json['name'], '제목 없음'),
      subtitle: stringValue(json['subtitle'] ?? json['number']),
      mood: stringValue(json['mood']),
      date: parsedDate,
      fileUri: json['file_uri'] as String?,
      fileUrl: json['file_url'] as String?,
      downloadUrl: json['download_url'] as String?,
    );
  }
}

/// Sorts by calendar day, keeping the input order within a day (List.sort is
/// not stable). A null date sorts first.
List<ScoreItem> sortScoresByDate(Iterable<ScoreItem> items) {
  final indexed = items.toList().asMap().entries.toList();
  indexed.sort((a, b) {
    final aDay = HymnDateUtils.dayOf(a.value.date ?? DateTime(0));
    final bDay = HymnDateUtils.dayOf(b.value.date ?? DateTime(0));
    final byDate = aDay.compareTo(bDay);
    return byDate != 0 ? byDate : a.key.compareTo(b.key);
  });
  return [for (final entry in indexed) entry.value];
}
