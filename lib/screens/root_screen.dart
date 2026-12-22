import 'dart:async';

import 'package:flutter/material.dart';
import '../data/api_client.dart';
import '../data/scores_api.dart';
import '../data/team_api.dart';
import '../models/score_item.dart';
import '../models/team_summary.dart';
import '../services/score_image_cache_service.dart';
import '../theme/app_theme.dart';
import '../widgets/team_selector.dart';
import 'conti_tab.dart';
import 'home_tab.dart';
import 'join_team_screen.dart';

typedef ScorePrefetcher = Future<void> Function(Iterable<String> urls);

class RootScreen extends StatefulWidget {
  const RootScreen({
    super.key,
    required this.scoresApi,
    required this.team,
    required this.teamApi,
    required this.onLogout,
    required this.onUnauthorized,
    required this.onTeamGone,
    required this.onTeamSelected,
    required this.onJoined,
    required this.onAlreadyMember,
    this.prefetch = ScoreImageCacheService.prefetchUrls,
  });

  static const Key logoutButtonKey = Key('root-logout');

  final ScoresApi scoresApi;
  final TeamSummary team;
  final TeamApi teamApi;
  final Future<void> Function() onLogout;
  final VoidCallback onUnauthorized;
  final VoidCallback onTeamGone;
  final ValueChanged<TeamSummary> onTeamSelected;
  final ValueChanged<TeamSummary> onJoined;
  final VoidCallback onAlreadyMember;
  final ScorePrefetcher prefetch;

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  int _index = 0;
  late Future<List<ScoreItem>> _scoresFuture;
  String _prefetchedKey = '';
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    _scoresFuture = _startLoad();
  }

  // ignore() keeps a failure that lands before FutureBuilder subscribes from
  // being reported as unhandled; listeners still receive it.
  Future<List<ScoreItem>> _startLoad() => _load()..ignore();

  Future<List<ScoreItem>> _load() async {
    try {
      return await widget.scoresApi.fetchScores(teamId: widget.team.id);
    } on ApiException catch (e) {
      if (mounted) {
        if (e.statusCode == 401) {
          widget.onUnauthorized();
        } else if (e.statusCode == 404) {
          widget.onTeamGone();
        }
      }
      rethrow;
    }
  }

  Future<void> _openJoin() async {
    final outcome = await Navigator.of(context).push<JoinOutcome>(
      MaterialPageRoute(
        builder: (_) => JoinTeamScreen(teamApi: widget.teamApi),
      ),
    );
    if (!mounted) return;
    switch (outcome) {
      case JoinedTeam(:final team):
        widget.onJoined(team);
      case AlreadyMember():
        widget.onAlreadyMember();
      case JoinSessionEnded():
        widget.onUnauthorized();
      case null:
        break;
    }
  }

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    await widget.onLogout();
    if (mounted) setState(() => _loggingOut = false);
  }

  Future<void> _refreshScores() async {
    setState(() {
      _scoresFuture = _startLoad();
    });
    await _scoresFuture;
  }

  void _prefetchScoreImages(List<ScoreItem> scores) {
    final urls = ScoreImageCacheService.urlsToPrefetch(scores);

    final key = urls.join('|');
    if (key.isEmpty || key == _prefetchedKey) {
      return;
    }
    _prefetchedKey = key;

    unawaited(widget.prefetch(urls));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ScoreItem>>(
      future: _scoresFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          debugPrint('Future builder error : ${snapshot.error}');
          debugPrint('Future builder stack trace : ${snapshot.stackTrace}');
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('악보를 불러오지 못했어요'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () {
                      setState(() {
                        _scoresFuture = _startLoad();
                      });
                    },
                    child: const Text('다시 시도'),
                  ),
                ],
              ),
            ),
          );
        }

        final scores = snapshot.data ?? const <ScoreItem>[];
        _prefetchScoreImages(scores);
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                TeamSelector(
                  current: widget.team,
                  teamApi: widget.teamApi,
                  onSelected: widget.onTeamSelected,
                  onJoinRequested: _openJoin,
                  onUnauthorized: widget.onUnauthorized,
                ),
                Expanded(
                  child: _index == 0
                      ? HomeTab(scores: scores, onRefresh: _refreshScores)
                      : ContiTab(scores: scores, onRefresh: _refreshScores),
                ),
              ],
            ),
          ),
          bottomNavigationBar: Container(
            padding: EdgeInsets.fromLTRB(
              0,
              8,
              0,
              MediaQuery.of(context).padding.bottom + 8,
            ),
            decoration: const BoxDecoration(
              color: AppColors.card,
              border: Border(top: BorderSide(color: Color(0x11000000))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _NavItem(
                  icon: Icons.auto_awesome_mosaic_rounded,
                  isActive: _index == 0,
                  onTap: () => setState(() => _index = 0),
                ),
                _NavItem(
                  icon: Icons.queue_music_rounded,
                  isActive: _index == 1,
                  onTap: () => setState(() => _index = 1),
                ),
                IconButton(
                  key: RootScreen.logoutButtonKey,
                  tooltip: '로그아웃',
                  icon: const Icon(Icons.logout_rounded),
                  color: AppColors.muted,
                  onPressed: _loggingOut ? null : _logout,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 64,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: isActive ? AppColors.accent : AppColors.muted),
            const SizedBox(height: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 2,
              decoration: BoxDecoration(
                color: isActive ? AppColors.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
