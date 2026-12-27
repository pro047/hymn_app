import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Asks before logging out. True only when the user confirmed.
Future<bool> confirmLogout(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.panel),
      titleTextStyle: Theme.of(context).textTheme.titleMedium,
      title: const Text('로그아웃할까요?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('로그아웃'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// The text button of the screens without the bottom bar.
class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key, required this.onLogout});

  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () async {
        if (await confirmLogout(context) && context.mounted) await onLogout();
      },
      child: const Text('로그아웃'),
    );
  }
}
