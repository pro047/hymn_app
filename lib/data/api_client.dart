import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.statusCode, this.path, this.baseUrl, {this.body = ''});

  final int statusCode;
  final String path;
  final String baseUrl;

  /// Response body decoded as UTF-8 (allowMalformed). Empty when unknown.
  final String body;

  @override
  String toString() =>
      'Exception: Failed to load $path ($statusCode) / $baseUrl';
}

class ApiClient {
  ApiClient({
    http.Client? httpClient,
    String? baseUrl,
    Duration timeout = defaultTimeout,
  })  : _httpClient = httpClient,
        _baseUrl = baseUrl ?? defaultBaseUrl,
        _timeout = timeout;

  static const Duration defaultTimeout = Duration(seconds: 15);

  // Read once on first use, so the env must be loaded before that.
  static final String defaultBaseUrl =
      dotenv.env['SCORES_API_URL'] ?? 'http://172.30.1.12:8000/scores';

  static const int _bodyHeadLength = 153;

  final http.Client? _httpClient;
  final String _baseUrl;
  final Duration _timeout;

  /// Sends `Authorization: Bearer <token>` only when [bearerToken] is given.
  /// Expiry propagates as [TimeoutException].
  Future<http.Response> get(String path, {String? bearerToken}) async {
    final uri = Uri.parse('$_baseUrl/$path');
    final headers = bearerToken == null
        ? null
        : {'authorization': 'Bearer $bearerToken'};
    final client = _httpClient;
    final request = client != null
        ? client.get(uri, headers: headers)
        : http.get(uri, headers: headers);
    final response = await request.timeout(_timeout);

    if (response.statusCode != 200) {
      throw _failure(response, path);
    }

    return response;
  }

  /// Any 2xx is success. Transport failures propagate as
  /// [http.ClientException], expiry as [TimeoutException].
  Future<http.Response> postJson(
    String path,
    Map<String, Object?> body, {
    Duration? timeout,
    String? bearerToken,
  }) async {
    final uri = Uri.parse('$_baseUrl/$path');
    final headers = {
      'content-type': 'application/json',
      if (bearerToken != null) 'authorization': 'Bearer $bearerToken',
    };
    final encoded = jsonEncode(body);
    final client = _httpClient;
    final request = client != null
        ? client.post(uri, headers: headers, body: encoded)
        : http.post(uri, headers: headers, body: encoded);
    final response = await request.timeout(timeout ?? _timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _failure(response, path);
    }

    return response;
  }

  ApiException _failure(http.Response response, String path) {
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    final head = body.length > _bodyHeadLength
        ? body.substring(0, _bodyHeadLength)
        : body;
    debugPrint('server=${response.headers['server']}');
    debugPrint('content-type=${response.headers['content-type']}');
    debugPrint('body(head)=$head');
    return ApiException(response.statusCode, path, _baseUrl, body: body);
  }
}
