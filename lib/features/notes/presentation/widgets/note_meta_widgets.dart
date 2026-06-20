import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';

const Color _noteTextGrey = NexusColors.darkTextSecondary;

class NoteMetaChip extends StatelessWidget {
  const NoteMetaChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white10),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: _noteTextGrey,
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
