import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({
    super.key,
    this.message,
    this.textStyle,
    this.indicatorColor,
  });

  final String? message;
  final TextStyle? textStyle;
  final Color? indicatorColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final resolvedIndicatorColor = indicatorColor ?? tokens.brandAccent;
    final resolvedTextStyle =
        textStyle ??
        TextStyle(
          color: tokens.textSecondary,
          fontSize: 13.5,
          height: 1.35,
          fontWeight: FontWeight.w600,
        );

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: resolvedIndicatorColor,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 14),
              Text(message!, textAlign: TextAlign.center, style: resolvedTextStyle),
            ],
          ],
        ),
      ),
    );
  }
}
