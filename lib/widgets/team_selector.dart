import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/team_api.dart';
import '../models/team_summary.dart';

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
    return InkWell(
      key: buttonKey,
      onTap: () => _open(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Flexible(
              child: Text(
                teamLabel(current),
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const Icon(Icons.arrow_drop_down_rounded),
          ],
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
            children: [
              for (final team in teams)
                ListTile(
                  key: TeamSelector.optionKey(team.id),
                  title: Text(teamLabel(team)),
                  trailing: team.id == widget.current.id
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(context)
                      .pop(team.id == widget.current.id ? null : team),
                ),
              ListTile(
                key: TeamSelector.joinOptionKey,
                leading: const Icon(Icons.add_rounded),
                title: const Text('코드로 팀 합류'),
                onTap: () => Navigator.of(context).pop(_SheetAction.join),
              ),
            ],
          );
        },
      ),
    );
  }
}
