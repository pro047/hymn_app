import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A text field with its label fixed above the box instead of floating in it.
class LabeledTextField extends StatelessWidget {
  const LabeledTextField({
    super.key,
    required this.label,
    required this.controller,
    this.fieldKey,
    this.keyboardType,
    this.textInputAction,
    this.autocorrect = true,
    this.obscureText = false,
    this.onSubmitted,
    this.autofillHints,
  });

  final String label;
  final TextEditingController controller;
  final Key? fieldKey;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool autocorrect;
  final bool obscureText;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
        borderRadius: AppRadius.control,
        borderSide: BorderSide(color: color),
      );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // Merged so screen readers announce the label together with the field.
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: AppColors.inkSub),
          ),
          const SizedBox(height: 6),
          TextField(
            key: fieldKey,
            controller: controller,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            autocorrect: autocorrect,
            obscureText: obscureText,
            onSubmitted: onSubmitted,
            autofillHints: autofillHints,
            // A 20 line plus 12 above and below makes the box 44 high.
            style: textTheme.bodyMedium?.copyWith(height: 20 / 15),
            decoration: InputDecoration(
              isDense: true,
              // Desktop and web densities would shrink the 44 height.
              visualDensity: VisualDensity.standard,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              filled: true,
              fillColor: AppColors.card,
              hoverColor: AppColors.card,
              enabledBorder: _border(AppColors.lineStrong),
              focusedBorder: _border(AppColors.accent),
            ),
          ),
        ],
      ),
    );
  }
}
