import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';

class NoteMetaChip extends StatelessWidget {
  const NoteMetaChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: tokens.textSecondary,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class NoteContextMetaRow extends StatelessWidget {
  const NoteContextMetaRow({super.key, required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) {
      return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: labels
          .map((label) => NoteMetaChip(label: label))
          .toList(growable: false),
    );
  }
}
