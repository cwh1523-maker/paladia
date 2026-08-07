import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/generation/data/generation_provenance.dart';

Future<void> showGenerationProvenanceSheet({
  required BuildContext context,
  required GenerationProvenance provenance,
  required String outputLabel,
  required DateTime createdAt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _GenerationProvenanceSheet(
      provenance: provenance,
      outputLabel: outputLabel,
      createdAt: createdAt,
    ),
  );
}

class _GenerationProvenanceSheet extends StatelessWidget {
  const _GenerationProvenanceSheet({
    required this.provenance,
    required this.outputLabel,
    required this.createdAt,
  });

  final GenerationProvenance provenance;
  final String outputLabel;
  final DateTime createdAt;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final status = _statusFor(provenance, tokens);
    return Semantics(
      container: true,
      label: 'Generation details for $outputLabel',
      child: Container(
        decoration: BoxDecoration(
          color: tokens.surfaceRaised,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(NexusRadius.sheet),
          ),
          border: Border(top: BorderSide(color: tokens.border)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.borderStrong,
                    borderRadius: BorderRadius.circular(NexusRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Generation details',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close generation details',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                    color: tokens.textPrimary,
                  ),
                ],
              ),
              Text(
                'Technical information for this saved $outputLabel.',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: status.softColor,
                  borderRadius: BorderRadius.circular(NexusRadius.lg),
                  border: Border.all(
                    color: status.color.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(status.icon, color: status.color, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status.title,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            status.description,
                            style: TextStyle(
                              color: tokens.textSecondary,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _DetailRow(
                icon: Icons.auto_awesome_outlined,
                label: 'Generation method',
                value: status.methodLabel,
              ),
              if (provenance.mode == GenerationMode.provider &&
                  provenance.model != null)
                _DetailRow(
                  icon: Icons.memory_rounded,
                  label: 'Model',
                  value: provenance.model!,
                ),
              _DetailRow(
                icon: Icons.schedule_rounded,
                label: 'Created',
                value: _formatDate(createdAt.toLocal()),
              ),
              const SizedBox(height: 12),
              Text(
                'Paladia stores only these technical generation details. Your source text, prompts, and provider credentials are not included here.',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static _ProvenanceStatus _statusFor(
    GenerationProvenance provenance,
    AppThemeTokens tokens,
  ) {
    return switch (provenance.mode) {
      GenerationMode.provider => _ProvenanceStatus(
        title: 'AI provider used',
        description: 'This output was returned by the configured AI model.',
        methodLabel: 'AI provider',
        icon: Icons.verified_outlined,
        color: tokens.success,
        softColor: tokens.success.withValues(alpha: 0.10),
      ),
      GenerationMode.deterministicFallback => _ProvenanceStatus(
        title: 'Built-in fallback used',
        description: _fallbackDescription(provenance.fallbackReason),
        methodLabel: 'Paladia built-in generator',
        icon: Icons.offline_bolt_outlined,
        color: tokens.warning,
        softColor: tokens.warning.withValues(alpha: 0.10),
      ),
      GenerationMode.unknown => _ProvenanceStatus(
        title: 'Details not recorded',
        description:
            'This output was saved before generation tracking was available.',
        methodLabel: 'Not recorded',
        icon: Icons.info_outline_rounded,
        color: tokens.textMuted,
        softColor: tokens.surfaceTint,
      ),
    };
  }

  static String _fallbackDescription(String? reason) {
    return switch (reason) {
      'provider_disabled' =>
        'The AI provider was disabled, so Paladia created this output locally.',
      'missing_provider_config' =>
        'Provider configuration was unavailable, so Paladia used its built-in generator.',
      'provider_timeout' =>
        'The AI request took too long, so Paladia used its built-in generator.',
      'provider_http_error' || 'provider_network_error' =>
        'The AI provider could not be reached, so Paladia used its built-in generator.',
      'provider_sparse_map' ||
      'provider_unsupported_relationship' ||
      'provider_invalid_payload' ||
      'unsafe_provider_edges' =>
        'The AI response did not pass Paladia quality checks, so the built-in generator was used.',
      _ => 'Paladia used its built-in generator to keep this output available.',
    };
  }

  static String _formatDate(DateTime value) {
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '${value.day} ${_monthName(value.month)} ${value.year}, '
        '${twoDigits(value.hour)}:${twoDigits(value.minute)}';
  }

  static String _monthName(int month) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[month - 1];
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tokens.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProvenanceStatus {
  const _ProvenanceStatus({
    required this.title,
    required this.description,
    required this.methodLabel,
    required this.icon,
    required this.color,
    required this.softColor,
  });

  final String title;
  final String description;
  final String methodLabel;
  final IconData icon;
  final Color color;
  final Color softColor;
}
