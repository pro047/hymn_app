import 'package:flutter/material.dart';

import '../models/team_summary.dart';
import '../theme/app_theme.dart';
import '../widgets/church_team_groups.dart';
import '../widgets/logout_button.dart';

class TeamPickScreen extends StatelessWidget {
  const TeamPickScreen({
    super.key,
    required this.teams,
    required this.onPicked,
    required this.onLogout,
  });

  final List<TeamSummary> teams;
  final ValueChanged<TeamSummary> onPicked;
  final Future<void> Function() onLogout;

  static Key optionKey(String teamId) => Key('team-pick-$teamId');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('팀을 골라 주세요',
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 20),
                  ChurchTeamGroups(
                    teams: teams,
                    rowKey: optionKey,
                    onTap: onPicked,
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 24),
                  LogoutButton(onLogout: onLogout),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
