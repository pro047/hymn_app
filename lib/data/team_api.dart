import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/team_summary.dart';
import 'api_client.dart';
import 'auth_api.dart';
import 'auth_session.dart';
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
  const JoinException(
    this.message, {
    this.alreadyMember = false,
    this.sessionEnded = false,
  });

  /// Shown verbatim.
  final String message;

  /// True only for a 409.
  final bool alreadyMember;

  /// True only for a 401 that a refresh could not recover.
  final bool sessionEnded;

  @override
  String toString() => 'JoinException: $message';
}

class TeamApi {
  /// [client] and [tokenStorage] are ignored when [session] is given.
  TeamApi({
    ApiClient? client,
    TokenStorage? tokenStorage,
    AuthSession? session,
  }) : _session = session ??
            AuthSession(client: client, tokenStorage: tokenStorage);

  final AuthSession _session;

  /// ApiException (incl. 401), SessionUnavailableException, ClientException
  /// and FormatException propagate.
  Future<List<TeamSummary>> fetchTeams() async {
    final response = await _session.get('teams');
    return parseTeams(utf8.decode(response.bodyBytes, allowMalformed: true));
  }

  /// Sends the code as typed (the server trims and lower-cases it).
  /// Every failure surfaces as [JoinException].
  Future<TeamSummary> join(String code) async {
    try {
      final response = await _session.postJson(
        'teams/join',
        {'join_code': code},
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
      throw JoinException(
        loginErrorMessage(e.statusCode, e.body),
        sessionEnded: e.statusCode == 401,
      );
    } on SessionUnavailableException {
      throw const JoinException(networkErrorMessage);
    } on http.ClientException {
      throw const JoinException(networkErrorMessage);
    } on TimeoutException {
      throw const JoinException(networkErrorMessage);
    } on FormatException {
      throw const JoinException(networkErrorMessage);
    }
  }
}
