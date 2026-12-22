import 'package:flutter/material.dart';

import '../data/team_api.dart';
import '../models/team_summary.dart';
import 'join_team_screen.dart';

class NoTeamScreen extends StatelessWidget {
  const NoTeamScreen({
    super.key,
    required this.teamApi,
    required this.onJoined,
    required this.onAlreadyMember,
    required this.onLogout,
    required this.onUnauthorized,
  });

  static const Key logoutButtonKey = Key('no-team-logout');

  final TeamApi teamApi;
  final ValueChanged<TeamSummary> onJoined;
  final VoidCallback onAlreadyMember;
  final Future<void> Function() onLogout;
  final VoidCallback onUnauthorized;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Text('속한 팀이 없습니다',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 24),
              JoinTeamForm(
                teamApi: teamApi,
                onJoined: onJoined,
                onAlreadyMember: onAlreadyMember,
                onUnauthorized: onUnauthorized,
              ),
              const SizedBox(height: 24),
              TextButton(
                key: logoutButtonKey,
                onPressed: () => onLogout(),
                child: const Text('로그아웃'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
