import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';

const _baseUrl = 'http://api.test/api';

void main() {
  test('joins the base url and path without an Authorization header',
      () async {
    late http.Request captured;
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response('[]', 200);
      }),
    );

    final response = await client.get('scores');

    expect(response.statusCode, 200);
    expect(captured.method, 'GET');
    expect(captured.url, Uri.parse('$_baseUrl/scores'));
    expect(captured.headers.containsKey('authorization'), isFalse);
  });

  test('throws ApiException carrying the status code on a short body',
      () async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient(
        (_) async => http.Response('{"detail":"x"}', 401),
      ),
    );

    expect(
      client.get('scores'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having(
              (e) => e.toString(),
              'message',
              'Exception: Failed to load scores (401) / $_baseUrl',
            ),
      ),
    );
  });

  test('throws ApiException on a body longer than the logged head',
      () async {
    final client = ApiClient(
      baseUrl: _baseUrl,
      httpClient: MockClient((_) async => http.Response('x' * 200, 500)),
    );

    expect(
      client.get('scores'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 500)),
    );
  });
}
