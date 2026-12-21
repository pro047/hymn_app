import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/team_summary.dart';
import 'api_client.dart';
import 'auth_api.dart';
import 'token_storage.dart';

const String alreadyMemberMessage = '이미 속한 팀입니다.';
const String joinCodeEmptyMessage = '초대 코드를 입력해 주세요';

/// null when the code may be sent; [joinCodeEmptyMessage] when it is blank.
String? validateJoinCode(String code) {
  return code.trim().isEmpty ? joinCodeEmptyMessage : null;
}

/// Throws [FormatException] unless [body] is a JSON list of valid teams.
List<TeamSummary> parseTeams(String body) {
  final payload = jsonDecode(body);
  if (payload is! List) {
    throw const FormatException('teams response is not a list');
  }
  return payload.map((item) {
    if (item is! Map<String, dynamic>) {
      throw const FormatException('team item is not a map');
    }
    return TeamSummary.fromJson(item);
  }).toList();
}

class JoinException implements Exception {
  const JoinException(this.message, {this.alreadyMember = false});

  /// Shown verbatim.
  final String message;

  /// True only for a 409.
  final bool alreadyMember;

  @override
  String toString() => 'JoinException: $message';
}

class TeamApi {
  TeamApi({ApiClient? client, TokenStorage? tokenStorage})
      : _client = client ?? ApiClient(),
        _tokenStorage = tokenStorage;

  final ApiClient _client;
  final TokenStorage? _tokenStorage;

  /// ApiException (incl. 401), ClientException and FormatException propagate.
  Future<List<TeamSummary>> fetchTeams() async {
    // Read on every call so a fresh login is picked up.
    final tokens = await _tokenStorage?.read();
    final response = await _client.get(
      'teams',
      bearerToken: tokens?.accessToken,
    );
    return parseTeams(utf8.decode(response.bodyBytes, allowMalformed: true));
  }

  /// Sends the code as typed (the server trims and lower-cases it).
  /// Every failure surfaces as [JoinException].
  Future<TeamSummary> join(String code) async {
    try {
      final tokens = await _tokenStorage?.read();
      final response = await _client.postJson(
        'teams/join',
        {'join_code': code},
        bearerToken: tokens?.accessToken,
      );
      final payload = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      if (payload is! Map<String, dynamic>) {
        throw const FormatException('join response is not a map');
      }
      return TeamSummary.fromJson(payload);
    } on ApiException catch (e) {
      if (e.statusCode == 409) {
        throw const JoinException(alreadyMemberMessage, alreadyMember: true);
      }
      throw JoinException(loginErrorMessage(e.statusCode, e.body));
    } on http.ClientException {
      throw const JoinException(networkErrorMessage);
    } on TimeoutException {
      throw const JoinException(networkErrorMessage);
    } on FormatException {
      throw const JoinException(networkErrorMessage);
    }
  }
}
