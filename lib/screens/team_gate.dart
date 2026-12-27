import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/scores_api.dart';
import '../data/team_api.dart';
import '../data/team_storage.dart';
import '../models/team_summary.dart';
import '../widgets/logout_button.dart';
import 'no_team_screen.dart';
import 'root_screen.dart';
import 'team_pick_screen.dart';

enum TeamLanding { none, single, pick }

/// Normal landing after login / restart without memory / 404: 0 / 1 / >=2.
TeamLanding teamLanding(List<TeamSummary> teams) {
  if (teams.isEmpty) return TeamLanding.none;
  if (teams.length == 1) return TeamLanding.single;
  return TeamLanding.pick;
}

/// Landing after a 409 on join: never goes straight to a list.
TeamLanding afterAlreadyMember(List<TeamSummary> teams) {
  return teams.isEmpty ? TeamLanding.none : TeamLanding.pick;
}

class TeamGate extends StatefulWidget {
  const TeamGate({
    super.key,
    required this.teamApi,
    required this.scoresApi,
    required this.teamStorage,
    required this.onLogout,
    required this.onUnauthorized,
    required this.prefetch,
  });

  final TeamApi teamApi;
  final ScoresApi scoresApi;
  final TeamStorage teamStorage;
  final Future<void> Function() onLogout;
  final VoidCallback onUnauthorized;
  final ScorePrefetcher prefetch;

  @override
  State<TeamGate> createState() => _TeamGateState();
}

enum _GateState { resolving, error, noTeam, pick, team }

class _TeamGateState extends State<TeamGate> {
  _GateState _state = _GateState.resolving;
  List<TeamSummary> _teams = const [];
  TeamSummary? _team;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    TeamSummary? remembered;
    try {
      remembered = await widget.teamStorage.read();
    } catch (e) {
      debugPrint('team read failed: $e');
    }
    if (!mounted) return;
    if (remembered != null) {
      setState(() {
        _team = remembered;
        _state = _GateState.team;
      });
      return;
    }
    await _land(afterConflict: false);
  }

  /// Asks the server for my teams and decides the screen.
  Future<void> _land({required bool afterConflict}) async {
    setState(() => _state = _GateState.resolving);

    final List<TeamSummary> teams;
    try {
      teams = await widget.teamApi.fetchTeams();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) {
        widget.onUnauthorized();
      } else {
        setState(() => _state = _GateState.error);
      }
      return;
    } catch (e) {
      debugPrint('teams load failed: $e');
      if (!mounted) return;
      setState(() => _state = _GateState.error);
      return;
    }
    if (!mounted) return;

    final landing =
        afterConflict ? afterAlreadyMember(teams) : teamLanding(teams);
    switch (landing) {
      case TeamLanding.none:
        setState(() => _state = _GateState.noTeam);
      case TeamLanding.single:
        await _enter(teams.single);
      case TeamLanding.pick:
        setState(() {
          _teams = teams;
          _state = _GateState.pick;
        });
    }
  }

  /// Remembers [team] (a failed write is only logged) and opens its list.
  Future<void> _enter(TeamSummary team) async {
    try {
      await widget.teamStorage.write(team);
    } catch (e) {
      debugPrint('team write failed: $e');
    }
    if (!mounted) return;
    setState(() {
      _team = team;
      _state = _GateState.team;
    });
  }

  Future<void> _teamGone() async {
    try {
      await widget.teamStorage.clear();
    } catch (e) {
      debugPrint('team clear failed: $e');
    }
    if (!mounted) return;
    await _land(afterConflict: false);
  }

  Future<void> _alreadyMember() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text(alreadyMemberMessage)),
    );
    await _land(afterConflict: true);
  }

  @override
  Widget build(BuildContext context) {
    switch (_state) {
      case _GateState.resolving:
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      case _GateState.error:
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('악보를 불러오지 못했어요'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => _land(afterConflict: false),
                  child: const Text('다시 시도'),
                ),
                const SizedBox(height: 12),
                LogoutButton(onLogout: widget.onLogout),
              ],
            ),
          ),
        );
      case _GateState.noTeam:
        return NoTeamScreen(
          teamApi: widget.teamApi,
          onJoined: _enter,
          onAlreadyMember: _alreadyMember,
          onLogout: widget.onLogout,
          onUnauthorized: widget.onUnauthorized,
        );
      case _GateState.pick:
        return TeamPickScreen(
          teams: _teams,
          onPicked: _enter,
          onLogout: widget.onLogout,
        );
      case _GateState.team:
        final team = _team!;
        return RootScreen(
          key: ValueKey(team.id),
          scoresApi: widget.scoresApi,
          team: team,
          teamApi: widget.teamApi,
          onLogout: widget.onLogout,
          onUnauthorized: widget.onUnauthorized,
          onTeamGone: _teamGone,
          onTeamSelected: _enter,
          onJoined: _enter,
          onAlreadyMember: _alreadyMember,
          prefetch: widget.prefetch,
        );
    }
  }
}
