import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';

class NoteActionDialog extends StatelessWidget {
  const NoteActionDialog({
    super.key,
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.content,
    required this.actions,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final Widget content;
  final List<NoteDialogButtonSpec> actions;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
        decoration: BoxDecoration(
          color: tokens.surfaceStrong,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: accentColor.withValues(alpha: 0.18)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 22,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.borderStrong,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Icon(icon, color: accentColor, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.surfaceTint,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: tokens.border),
              ),
              child: content,
            ),
            const SizedBox(height: 22),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final action in actions) _DialogActionButton(spec: action),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class NoteDialogButtonSpec {
  const NoteDialogButtonSpec({
    required this.label,
    required this.onPressed,
    this.isPrimary = false,
    this.isDestructive = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isPrimary;
  final bool isDestructive;
}

class _DialogActionButton extends StatelessWidget {
  const _DialogActionButton({required this.spec});

  final NoteDialogButtonSpec spec;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final backgroundColor = spec.isDestructive
        ? tokens.danger
        : (spec.isPrimary ? tokens.notes : Colors.transparent);
    final foregroundColor = spec.isDestructive
        ? tokens.textInverse
        : (spec.isPrimary ? tokens.canvas : tokens.notes);

    return TextButton(
      onPressed: spec.onPressed,
      style: TextButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      child: Text(
        spec.label,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }
}
