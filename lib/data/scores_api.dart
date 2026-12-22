import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/score_item.dart';
import 'api_client.dart';
import 'auth_session.dart';
import 'token_storage.dart';

class ScoresApi {
  /// [client] and [tokenStorage] are ignored when [session] is given.
  ScoresApi({
    ApiClient? client,
    TokenStorage? tokenStorage,
    AuthSession? session,
  }) : _session = session ??
            AuthSession(client: client, tokenStorage: tokenStorage);

  final AuthSession _session;

  Future<List<ScoreItem>> fetchScores({required String teamId}) async {
    final response = await _session.get(
      'teams/${Uri.encodeComponent(teamId)}/scores',
    );

    debugPrint('payload : ${response.body}');

    final payload = jsonDecode(response.body);

    if (payload is List) {
      return payload
          .whereType<Map<String, dynamic>>()
          .map(ScoreItem.fromJson)
          .toList();
    }

    if (payload is Map && payload['data'] is List) {
      final data = payload['data'] as List;
      return data
          .whereType<Map<String, dynamic>>()
          .map(ScoreItem.fromJson)
          .toList();
    }

    return [];
  }
}
