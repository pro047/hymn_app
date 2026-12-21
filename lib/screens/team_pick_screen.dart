import 'package:flutter/material.dart';

import '../models/team_summary.dart';

class TeamPickScreen extends StatelessWidget {
  const TeamPickScreen({super.key, required this.teams, required this.onPicked});

  final List<TeamSummary> teams;
  final ValueChanged<TeamSummary> onPicked;

  static Key optionKey(String teamId) => Key('team-pick-$teamId');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          children: [
            Text('팀을 골라 주세요',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            for (final team in teams)
              ListTile(
                key: optionKey(team.id),
                title: Text(teamLabel(team)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => onPicked(team),
              ),
          ],
        ),
      ),
    );
  }
}
