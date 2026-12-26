import 'dart:async';

import 'package:flutter/material.dart';

import '../data/app_updater.dart';
import '../models/update_info.dart';
import '../screens/score_pager_screen.dart';
import 'update_dialog.dart';

/// Checks for a new version once and announces it over [child]. The child is
/// shown right away and never waits for the check.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, this.updater, required this.child});

  final AppUpdater? updater;
  final Widget child;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> {
  late final AppUpdater _updater = widget.updater ?? const AppUpdater();
  UpdateInfo? _pending;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs again when the route above this one closes.
    final isCurrent = ModalRoute.isCurrentOf(context) ?? false;
    if (isCurrent && _pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showPending());
    }
  }

  Future<void> _check() async {
    final info = await _updater.check();
    if (info == null || !mounted || _isScoreOpen()) return;
    _pending = info;
    _showPending();
  }

  bool _isScoreOpen() {
    var open = false;
    // Returning true at once only reads the top route; nothing is popped.
    Navigator.of(context).popUntil((route) {
      open = route is ScorePagerRoute;
      return true;
    });
    return open;
  }

  /// Waits while the team sheet or the join screen is open: they close
  /// themselves with pop(), which would close this dialog instead.
  void _showPending() {
    final info = _pending;
    if (info == null || !mounted) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _pending = null;
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => UpdateDialog(updater: _updater, info: info),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
