import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/team_summary.dart';

abstract class TeamStorage {
  /// The remembered team, or null (nothing stored, unreadable, or corrupt).
  Future<TeamSummary?> read();

  Future<void> write(TeamSummary team);

  Future<void> clear();
}

class SecureTeamStorage implements TeamStorage {
  SecureTeamStorage({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const currentTeamKey = 'team.current';

  final FlutterSecureStorage _storage;

  @override
  Future<TeamSummary?> read() async {
    String? raw;
    try {
      raw = await _storage.read(key: currentTeamKey);
    } catch (e) {
      debugPrint('team storage unreadable: $e');
      await _clearQuietly();
      return null;
    }
    if (raw == null) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return TeamSummary.fromJson(decoded);
      }
    } on FormatException catch (e) {
      debugPrint('team storage corrupt: $e');
    }
    await _clearQuietly();
    return null;
  }

  @override
  Future<void> write(TeamSummary team) =>
      _storage.write(key: currentTeamKey, value: jsonEncode(team.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: currentTeamKey);

  Future<void> _clearQuietly() async {
    try {
      await clear();
    } catch (e) {
      debugPrint('team storage clear failed: $e');
    }
  }
}
