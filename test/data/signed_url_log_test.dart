import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/scores_api.dart';
import 'package:hymn_app/services/score_image_cache_service.dart';
import 'package:hymn_app/widgets/score_cached_image.dart';

const _signedUrl = 'https://s3.test/a.png?X-Amz-Signature=secret';

// The error text itself carries the url.
final _signedUrlError = HttpException(
  'Invalid statusCode: 403',
  uri: Uri.parse(_signedUrl),
);

class _FailingCacheManager implements BaseCacheManager {
  @override
  Future<FileInfo> downloadFile(
    String url, {
    String? key,
    Map<String, String>? authHeaders,
    bool force = false,
  }) async {
    throw _signedUrlError;
  }

  @override
  Future<Never> getSingleFile(
    String url, {
    String? key,
    Map<String, String>? headers,
  }) async {
    throw _signedUrlError;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// debugPrint also writes to logcat in release builds, and a signed URL opens
// the score without a login.
void main() {
  late List<String> logs;

  Future<void> captureLogs(Future<void> Function() body) async {
    logs = [];
    final original = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    try {
      await body();
    } finally {
      debugPrint = original;
    }
  }

  void expectNoSignedUrl() {
    expect(logs.join('\n'), isNot(contains('s3.test')));
    expect(logs.join('\n'), isNot(contains('X-Amz-Signature')));
  }

  setUpAll(() {
    dotenv.loadFromString(envString: 'SCORES_API_URL=http://api.test/api');
  });

  test('fetching the score list does not log signed urls', () async {
    await captureLogs(() async {
      final scores = await http.runWithClient(
        () => ScoresApi().fetchScores(teamId: 't1'),
        () => MockClient(
          (_) async => http.Response(
            jsonEncode([
              {'id': 's1', 'title': 'First', 'download_url': _signedUrl},
            ]),
            200,
          ),
        ),
      );
      expect(scores.single.imageUrl, _signedUrl);
    });

    expectNoSignedUrl();
  });

  test('a failed prefetch logs the failure without the url', () async {
    await captureLogs(() async {
      await ScoreImageCacheService.prefetchUrls(
        [_signedUrl],
        cacheManager: _FailingCacheManager(),
      );
    });

    expect(logs, contains(startsWith('Score image prefetch failed')));
    expectNoSignedUrl();
  });

  testWidgets('a failed image logs the failure without the url',
      (tester) async {
    await captureLogs(() async {
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      );
      final image = const ScoreCachedImage(imageUrl: _signedUrl).build(context)
          as CachedNetworkImage;
      image.errorWidget!(context, _signedUrl, _signedUrlError);
    });

    expect(logs, contains(startsWith('Score image load failed')));
    expectNoSignedUrl();
  });
}
