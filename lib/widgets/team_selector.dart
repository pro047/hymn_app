import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/team_api.dart';
import '../models/team_summary.dart';
import '../theme/app_theme.dart';
import 'church_team_groups.dart';

enum _SheetAction { join, unauthorized }

class TeamSelector extends StatelessWidget {
  const TeamSelector({
    super.key,
    required this.current,
    required this.teamApi,
    required this.onSelected,
    required this.onJoinRequested,
    required this.onUnauthorized,
  });

  static const Key buttonKey = Key('team-selector');
  static Key optionKey(String teamId) => Key('team-option-$teamId');
  static const Key joinOptionKey = Key('team-option-join');

  final TeamSummary current;
  final TeamApi teamApi;
  final ValueChanged<TeamSummary> onSelected;
  final VoidCallback onJoinRequested;
  final VoidCallback onUnauthorized;

  Future<void> _open(BuildContext context) async {
    // Result: a TeamSummary (other team), a _SheetAction, or null (closed).
    final result = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadius.panel.topLeft),
      ),
      builder: (_) => _TeamSheet(current: current, teamApi: teamApi),
    );
    switch (result) {
      case TeamSummary team:
        onSelected(team);
      case _SheetAction.join:
        onJoinRequested();
      case _SheetAction.unauthorized:
        onUnauthorized();
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Painted by the Material itself so the press effect stays visible on top.
    return Material(
      color: AppColors.card,
      shape: const Border(bottom: BorderSide(color: AppColors.line)),
      child: SafeArea(
        bottom: false,
        child: InkWell(
          key: buttonKey,
          onTap: () => _open(context),
          child: Container(
            height: 48,
            // The bottom 1 is the line.
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 1),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    teamLabel(current),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: AppColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TeamSheet extends StatefulWidget {
  const _TeamSheet({required this.current, required this.teamApi});

  final TeamSummary current;
  final TeamApi teamApi;

  @override
  State<_TeamSheet> createState() => _TeamSheetState();
}

class _TeamSheetState extends State<_TeamSheet> {
  late Future<List<TeamSummary>> _teams;

  @override
  void initState() {
    super.initState();
    _teams = _start();
  }

  // ignore() keeps a failure that lands before FutureBuilder subscribes from
  // being reported as unhandled; listeners still receive it.
  Future<List<TeamSummary>> _start() => _load()..ignore();

  Future<List<TeamSummary>> _load() async {
    try {
      return await widget.teamApi.fetchTeams();
    } on ApiException catch (e) {
      if (e.statusCode == 401 && mounted) {
        Navigator.of(context).pop(_SheetAction.unauthorized);
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: FutureBuilder<List<TeamSummary>>(
        future: _teams,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return SizedBox(
              height: 160,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('악보를 불러오지 못했어요'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => setState(() {
                        _teams = _start();
                      }),
                      child: const Text('다시 시도'),
                    ),
                  ],
                ),
              ),
            );
          }

          final teams = snapshot.data ?? const <TeamSummary>[];
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(top: 20, bottom: 8),
            children: [
              if (teams.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: ChurchTeamGroups(
                    teams: teams,
                    rowKey: TeamSelector.optionKey,
                    currentTeamId: widget.current.id,
                    onTap: (team) => Navigator.of(context)
                        .pop(team.id == widget.current.id ? null : team),
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(height: 1, thickness: 1, color: AppColors.line),
              ],
              ListTile(
                key: TeamSelector.joinOptionKey,
                minTileHeight: 56,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: const Icon(Icons.add_rounded),
                title: Text('코드로 팀 합류',
                    style: Theme.of(context).textTheme.bodyMedium),
                onTap: () => Navigator.of(context).pop(_SheetAction.join),
              ),
            ],
          );
        },
      ),
    );
  }
}
