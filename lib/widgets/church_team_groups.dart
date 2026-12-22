import 'package:flutter/material.dart';

import '../models/team_summary.dart';
import '../theme/app_theme.dart';

/// Teams grouped by church: the church name once, then a panel of team names.
class ChurchTeamGroups extends StatelessWidget {
  const ChurchTeamGroups({
    super.key,
    required this.teams,
    required this.rowKey,
    required this.onTap,
    this.currentTeamId,
    this.trailing,
  });

  final List<TeamSummary> teams;
  final Key Function(String teamId) rowKey;
  final ValueChanged<TeamSummary> onTap;

  /// The row drawn as selected, with a check mark instead of [trailing].
  final String? currentTeamId;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final groups = groupTeamsByChurch(teams);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, group) in groups.indexed) ...[
          if (index > 0) const SizedBox(height: 20),
          if (group.first.churchName.isNotEmpty) ...[
            Semantics(
              header: true,
              child: Text(
                group.first.churchName,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(height: 8),
          ],
          _panel(context, group),
        ],
      ],
    );
  }

  // A Material, not a decorated Container, so row ink and tints stay visible.
  Widget _panel(BuildContext context, List<TeamSummary> group) {
    return Material(
      color: AppColors.card,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.panel,
        side: BorderSide(color: AppColors.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, team) in group.indexed) ...[
            if (index > 0)
              const Divider(height: 1, thickness: 1, color: AppColors.line),
            _row(context, team),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, TeamSummary team) {
    final selected = team.id == currentTeamId;
    return ListTile(
      key: rowKey(team.id),
      minTileHeight: 56,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      selected: selected,
      selectedTileColor: AppColors.selected,
      title: Text(
        team.name,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
            ),
      ),
      trailing: selected
          ? const Icon(Icons.check_rounded, color: AppColors.accentInk)
          : trailing,
      onTap: () => onTap(team),
    );
  }
}
