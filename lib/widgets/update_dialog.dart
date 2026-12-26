import 'dart:async';

import 'package:flutter/material.dart';

import '../data/app_updater.dart';
import '../models/update_info.dart';
import '../theme/app_theme.dart';

enum _Phase { prompt, downloading, failed }

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.updater, required this.info});

  final AppUpdater updater;
  final UpdateInfo info;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  _Phase _phase = _Phase.prompt;
  ApkDownload? _download;

  /// Null while the total size is unknown.
  int? _percent;

  // The state stays mounted during the exit animation, so mounted alone cannot
  // tell that the dialog was closed.
  bool _closed = false;

  @override
  void dispose() {
    _download?.cancel();
    super.dispose();
  }

  Future<void> _update() async {
    // A second tap can land before the rebuild removes the button.
    if (_closed || _phase == _Phase.downloading) return;
    final download = widget.updater.download(widget.info);
    _download = download;
    setState(() {
      _phase = _Phase.downloading;
      _percent = null;
    });

    final path = await download.start(_onProgress);
    if (_closed || !mounted) return;

    var opened = false;
    if (path != null) {
      try {
        await widget.updater.platform.install(path);
        opened = true;
      } catch (e) {
        debugPrint('opening the installer failed: $e');
      }
      if (_closed || !mounted) return;
    }

    if (opened) {
      _close();
    } else {
      setState(() => _phase = _Phase.failed);
    }
  }

  void _onProgress(int received, int? total) {
    if (_closed || !mounted || total == null || total <= 0) return;
    final percent = (received * 100 ~/ total).clamp(0, 100);
    if (percent != _percent) setState(() => _percent = percent);
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _download?.cancel();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      // Back and a tap outside close the dialog except while downloading.
      canPop: _phase != _Phase.downloading,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _closed = true;
      },
      child: switch (_phase) {
        _Phase.prompt => _dialog(
            title: '새 버전이 있습니다',
            actions: [
              TextButton(onPressed: _close, child: const Text('나중에')),
              FilledButton(onPressed: _update, child: const Text('업데이트')),
            ],
          ),
        _Phase.downloading => _dialog(
            content: _progress(),
            actions: [
              TextButton(onPressed: _close, child: const Text('취소')),
            ],
          ),
        _Phase.failed => _dialog(
            title: '업데이트를 받지 못했습니다',
            actions: [
              TextButton(onPressed: _close, child: const Text('닫기')),
              FilledButton(onPressed: _update, child: const Text('다시 시도')),
            ],
          ),
      },
    );
  }

  Widget _dialog({
    String? title,
    Widget? content,
    required List<Widget> actions,
  }) {
    return AlertDialog(
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.panel),
      titleTextStyle: Theme.of(context).textTheme.titleMedium,
      title: title == null ? null : Text(title),
      content: content,
      actions: actions,
    );
  }

  Widget _progress() {
    final percent = _percent;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LinearProgressIndicator(
          value: percent == null ? null : percent / 100,
          color: AppColors.accent,
          backgroundColor: AppColors.selected,
        ),
        if (percent != null) ...[
          const SizedBox(height: 12),
          Text('$percent%', style: Theme.of(context).textTheme.bodyMedium),
        ],
      ],
    );
  }
}
