import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class Pill extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback? onTap;

  const Pill({
    super.key,
    required this.label,
    this.isActive = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.control,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? AppColors.selected : null,
          borderRadius: AppRadius.control,
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isActive ? AppColors.accentInk : AppColors.inkSub,
                fontWeight: isActive ? FontWeight.w500 : FontWeight.w400,
              ),
        ),
      ),
    );
  }
}
