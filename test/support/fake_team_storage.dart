import 'package:hymn_app/data/team_storage.dart';
import 'package:hymn_app/models/team_summary.dart';

class FakeTeamStorage implements TeamStorage {
  FakeTeamStorage({
    TeamSummary? initial,
    this.failRead = false,
    this.failWrite = false,
    this.failClear = false,
  }) : _team = initial;

  TeamSummary? _team;

  /// When true the matching call throws instead of touching the team.
  bool failRead;
  bool failWrite;
  bool failClear;

  int readCount = 0;
  int writeCount = 0;
  int clearCount = 0;

  /// What is stored right now, without counting as a read.
  TeamSummary? get current => _team;

  @override
  Future<TeamSummary?> read() async {
    readCount++;
    if (failRead) throw StateError('fake team read failure');
    return _team;
  }

  @override
  Future<void> write(TeamSummary team) async {
    writeCount++;
    if (failWrite) throw StateError('fake team write failure');
    _team = team;
  }

  @override
  Future<void> clear() async {
    clearCount++;
    if (failClear) throw StateError('fake team clear failure');
    _team = null;
  }
}
