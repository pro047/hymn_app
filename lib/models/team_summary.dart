import 'package:flutter/foundation.dart';

@immutable
class TeamSummary {
  const TeamSummary({
    required this.id,
    required this.name,
    required this.churchId,
    required this.churchName,
    required this.role,
  });

  final String id;
  final String name;
  final String churchId;
  final String churchName;
  final String role;

  /// Keys: id, name, church_id, church_name, role (server snake_case).
  /// Throws [FormatException] unless id and name are non-empty strings and
  /// the other three are strings (church_name may be "").
  factory TeamSummary.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final churchId = json['church_id'];
    final churchName = json['church_name'];
    final role = json['role'];
    if (id is String &&
        id.isNotEmpty &&
        name is String &&
        name.isNotEmpty &&
        churchId is String &&
        churchName is String &&
        role is String) {
      return TeamSummary(
        id: id,
        name: name,
        churchId: churchId,
        churchName: churchName,
        role: role,
      );
    }
    throw const FormatException('invalid team summary');
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'church_id': churchId,
        'church_name': churchName,
        'role': role,
      };

  @override
  bool operator ==(Object other) =>
      other is TeamSummary &&
      other.id == id &&
      other.name == name &&
      other.churchId == churchId &&
      other.churchName == churchName &&
      other.role == role;

  @override
  int get hashCode => Object.hash(id, name, churchId, churchName, role);
}

/// "교회 이름 · 팀 이름"; just the team name when the church name is empty.
String teamLabel(TeamSummary team) =>
    team.churchName.isEmpty ? team.name : '${team.churchName} · ${team.name}';

/// Groups by church id, not name. Churches keep the order they first appear
/// in, and teams keep their order within a church.
List<List<TeamSummary>> groupTeamsByChurch(List<TeamSummary> teams) {
  final groups = <String, List<TeamSummary>>{};
  for (final team in teams) {
    groups.putIfAbsent(team.churchId, () => []).add(team);
  }
  return groups.values.toList();
}
