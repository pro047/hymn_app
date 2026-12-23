import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Outlined card that clips its content to the rounded corners.
class Panel extends StatelessWidget {
  final Widget child;

  const Panel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    // A Material (not a decorated Container) so that row ink is visible and
    // the outline is painted above the clipped content.
    return Material(
      color: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.panel,
        side: BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(1), child: child),
    );
  }
}
