import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/shared/widgets/nexus_icon.dart';

Future<bool?> showNexusSuccessSheet({
  required BuildContext context,
  required String title,
  required String message,
  required Color accent,
  required String primaryLabel,
  String iconAsset = NexusIcons.circleCheck,
  String? secondaryLabel,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      return _NexusSuccessSheet(
        title: title,
        message: message,
        accent: accent,
        primaryLabel: primaryLabel,
        secondaryLabel: secondaryLabel,
        iconAsset: iconAsset,
      );
    },
  );
}

class _NexusSuccessSheet extends StatelessWidget {
  const _NexusSuccessSheet({
    required this.title,
    required this.message,
    required this.accent,
    required this.primaryLabel,
    required this.iconAsset,
    this.secondaryLabel,
  });

  final String title;
  final String message;
  final Color accent;
  final String primaryLabel;
  final String iconAsset;
  final String? secondaryLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomPadding * 0.2),
        decoration: BoxDecoration(
          color: tokens.surfaceRaised,
          borderRadius: BorderRadius.circular(NexusRadius.sheet),
          border: Border.all(color: tokens.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.34),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.borderStrong.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(NexusRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: accent.withValues(alpha: 0.22)),
                ),
                child: Center(
                  child: NexusIcon(iconAsset, color: accent, size: 25),
                ),
              ),
            ),
            const SizedBox(height: 17),
            Text(
              title,
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 21,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 14,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: tokens.textInverse,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(NexusRadius.md),
                ),
              ),
              child: Text(
                primaryLabel,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (secondaryLabel != null) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: TextButton.styleFrom(
                  foregroundColor: tokens.textSecondary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(
                  secondaryLabel!,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
