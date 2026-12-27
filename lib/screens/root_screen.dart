import 'dart:async';

import 'package:flutter/material.dart';
import '../data/api_client.dart';
import '../data/scores_api.dart';
import '../data/team_api.dart';
import '../models/score_item.dart';
import '../models/team_summary.dart';
import '../services/score_image_cache_service.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/logout_button.dart';
import '../widgets/team_selector.dart';
import 'conti_tab.dart';
import 'home_tab.dart';
import 'join_team_screen.dart';
import 'score_pager_screen.dart';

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
    this.now = DateTime.now,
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

  /// Clock, replaced in tests.
  final DateTime Function() now;

  @override
  State<RootScreen> createState() => _RootScreenState();
}

/// handedOver: a 401 or 404 the gate takes care of.
enum _LoadResult { loaded, failed, handedOver }

class _RootScreenState extends State<RootScreen> with WidgetsBindingObserver {
  static const Duration _staleAfter = Duration(minutes: 10);

  int _index = 0;

  /// The last list received. Null until the first load succeeds.
  List<ScoreItem>? _scores;
  DateTime? _loadedAt;
  bool _firstLoadFailed = false;
  Future<_LoadResult>? _loading;

  /// The week the user chose on the conti tab, kept while the home is shown.
  MonthWeek? _contiWeek;
  String _prefetchedKey = '';
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final loadedAt = _loadedAt;
    if (state != AppLifecycleState.resumed || loadedAt == null) return;
    if (widget.now().difference(loadedAt) < _staleAfter) return;
    unawaited(_load());
  }

  /// Never throws. Calls made while a load is running share it.
  Future<_LoadResult> _load() =>
      _loading ??= _fetch().whenComplete(() => _loading = null);

  Future<_LoadResult> _fetch() async {
    try {
      final scores = await widget.scoresApi.fetchScores(teamId: widget.team.id);
      if (!mounted) return _LoadResult.handedOver;
      setState(() {
        _scores = scores;
        _loadedAt = widget.now();
      });
      _prefetchScoreImages(scores);
      return _LoadResult.loaded;
    } catch (e, stackTrace) {
      debugPrint('Scores load error : $e');
      debugPrint('Scores load stack trace : $stackTrace');
      if (!mounted) return _LoadResult.handedOver;
      setState(() => _firstLoadFailed = true);
      if (e is ApiException && (e.statusCode == 401 || e.statusCode == 404)) {
        // The gate replaces this screen, which an open score would cover.
        Navigator.of(context).popUntil((route) => route is! ScorePagerRoute);
        e.statusCode == 401 ? widget.onUnauthorized() : widget.onTeamGone();
        return _LoadResult.handedOver;
      }
      return _LoadResult.failed;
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
    if (!await confirmLogout(context) || !mounted) return;
    setState(() => _loggingOut = true);
    await widget.onLogout();
    if (mounted) setState(() => _loggingOut = false);
  }

  /// Asked for by the user, so a failure is told. The list stays either way.
  Future<List<ScoreItem>?> _refreshScores() async {
    if (!mounted) return null;
    final result = await _load();
    if (!mounted) return null;
    if (result == _LoadResult.failed) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('새로고침하지 못했어요')));
    }
    return result == _LoadResult.loaded ? _scores : null;
  }

  void _prefetchScoreImages(List<ScoreItem> scores) {
    final urls = ScoreImageCacheService.urlsToPrefetch(
      scores,
      now: widget.now(),
    );

    final key = urls.join('|');
    if (key.isEmpty || key == _prefetchedKey) {
      return;
    }
    _prefetchedKey = key;

    unawaited(widget.prefetch(urls));
  }

  @override
  Widget build(BuildContext context) {
    final scores = _scores;
    if (scores == null) {
      if (!_firstLoadFailed) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('악보를 불러오지 못했어요'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  setState(() => _firstLoadFailed = false);
                  unawaited(_load());
                },
                child: const Text('다시 시도'),
              ),
              const SizedBox(height: 12),
              LogoutButton(onLogout: widget.onLogout),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Column(
        children: [
          TeamSelector(
            current: widget.team,
            teamApi: widget.teamApi,
            onSelected: widget.onTeamSelected,
            onJoinRequested: _openJoin,
            onUnauthorized: widget.onUnauthorized,
          ),
          Expanded(
            // The team bar already covers the top inset. The Builder gives
            // the Scaffold body's insets, without the bottom one.
            child: Builder(
              builder: (context) => MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: _index == 0
                    ? HomeTab(
                        scores: scores,
                        onRefresh: _refreshScores,
                        now: widget.now,
                      )
                    : ContiTab(
                        scores: scores,
                        onRefresh: _refreshScores,
                        now: widget.now,
                        initialWeek: _contiWeek,
                        onWeekChanged: (week) => _contiWeek = week,
                      ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        height: 56 + MediaQuery.of(context).padding.bottom,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom,
        ),
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _NavItem(
              icon: Icons.auto_awesome_mosaic_rounded,
              label: '홈',
              isActive: _index == 0,
              onTap: () => setState(() => _index = 0),
            ),
            _NavItem(
              icon: Icons.queue_music_rounded,
              label: '콘티',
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
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;

  /// Read by screen readers only.
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      selected: isActive,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.control,
        child: Container(
          width: 64,
          height: 44,
          decoration: BoxDecoration(
            color: isActive ? AppColors.selected : null,
            borderRadius: AppRadius.control,
          ),
          child: Icon(
            icon,
            color: isActive ? AppColors.accentInk : AppColors.muted,
          ),
        ),
      ),
    );
  }
}
