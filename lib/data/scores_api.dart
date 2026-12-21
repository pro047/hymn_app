import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/score_item.dart';
import 'api_client.dart';
import 'token_storage.dart';

class ScoresApi {
  ScoresApi({ApiClient? client, TokenStorage? tokenStorage})
      : _client = client ?? ApiClient(),
        _tokenStorage = tokenStorage;

  final ApiClient _client;
  final TokenStorage? _tokenStorage;

  Future<List<ScoreItem>> fetchScores({required String teamId}) async {
    // Read on every call so a fresh login is picked up.
    final tokens = await _tokenStorage?.read();
    final response = await _client.get(
      'teams/${Uri.encodeComponent(teamId)}/scores',
      bearerToken: tokens?.accessToken,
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
