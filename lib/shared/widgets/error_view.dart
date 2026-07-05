import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';

class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.onRetry,
    this.messageStyle,
    this.iconColor,
  });

  final String message;
  final VoidCallback? onRetry;
  final TextStyle? messageStyle;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final resolvedIconColor = iconColor ?? tokens.danger;
    final resolvedTextStyle =
        messageStyle ??
        TextStyle(
          color: tokens.textSecondary,
          fontSize: 14,
          height: 1.42,
          fontWeight: FontWeight.w600,
        );

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: resolvedIconColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: resolvedIconColor.withValues(alpha: 0.36),
                  ),
                ),
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 25,
                  color: resolvedIconColor,
                ),
              ),
              const SizedBox(height: 14),
              Text(message, textAlign: TextAlign.center, style: resolvedTextStyle),
              if (onRetry != null) ...[
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.brandAccent,
                    foregroundColor: tokens.textInverse,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
