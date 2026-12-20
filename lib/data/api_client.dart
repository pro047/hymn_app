import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.statusCode, this.path, this.baseUrl);

  final int statusCode;
  final String path;
  final String baseUrl;

  @override
  String toString() =>
      'Exception: Failed to load $path ($statusCode) / $baseUrl';
}

class ApiClient {
  ApiClient({http.Client? httpClient, String? baseUrl})
      : _httpClient = httpClient,
        _baseUrl = baseUrl ?? defaultBaseUrl;

  // Read once on first use, so the env must be loaded before that.
  static final String defaultBaseUrl =
      dotenv.env['SCORES_API_URL'] ?? 'http://172.30.1.12:8000/scores';

  static const int _bodyHeadLength = 153;

  final http.Client? _httpClient;
  final String _baseUrl;

  Future<http.Response> get(String path) async {
    final uri = Uri.parse('$_baseUrl/$path');
    final client = _httpClient;
    final response =
        client != null ? await client.get(uri) : await http.get(uri);

    if (response.statusCode != 200) {
      final body = response.body;
      final head = body.length > _bodyHeadLength
          ? body.substring(0, _bodyHeadLength)
          : body;
      debugPrint('server=${response.headers['server']}');
      debugPrint('content-type=${response.headers['content-type']}');
      debugPrint('body(head)=$head');
      throw ApiException(response.statusCode, path, _baseUrl);
    }

    return response;
  }
}
