import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.message,
    this.icon,
    this.textStyle,
    this.iconColor,
  });

  final String message;
  final IconData? icon;
  final TextStyle? textStyle;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final resolvedTextStyle =
        textStyle ??
        TextStyle(
          color: tokens.textSecondary,
          fontSize: 14,
          height: 1.42,
          fontWeight: FontWeight.w600,
        );
    final resolvedIconColor = iconColor ?? tokens.textMuted;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: tokens.surfaceRaised.withValues(alpha: 0.72),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: tokens.border.withValues(alpha: 0.58),
                    ),
                  ),
                  child: Icon(icon, size: 25, color: resolvedIconColor),
                ),
                const SizedBox(height: 14),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: resolvedTextStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
