import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/score_item.dart';
import 'api_client.dart';

class ScoresApi {
  ScoresApi({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<List<ScoreItem>> fetchScores() async {
    final response = await _client.get('scores');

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
