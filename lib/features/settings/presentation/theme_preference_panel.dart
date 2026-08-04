import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/app/theme_controller.dart';

class ThemePreferencePanel extends StatelessWidget {
  const ThemePreferencePanel({required this.controller, super.key});

  final ThemeController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: tokens.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border.withValues(alpha: 0.74)),
      ),
      child: Column(
        children: [
          _ThemePreferenceOption(
            preference: AppThemePreference.system,
            icon: Icons.brightness_auto_rounded,
            description: 'Follow this phone’s appearance setting.',
            selected: controller.preference == AppThemePreference.system,
            onSelect: () => controller.select(AppThemePreference.system),
          ),
          Divider(height: 1, indent: 68, color: tokens.border.withValues(alpha: 0.62)),
          _ThemePreferenceOption(
            preference: AppThemePreference.light,
            icon: Icons.light_mode_rounded,
            description: 'Use the calm cream and blue study theme.',
            selected: controller.preference == AppThemePreference.light,
            onSelect: () => controller.select(AppThemePreference.light),
          ),
          Divider(height: 1, indent: 68, color: tokens.border.withValues(alpha: 0.62)),
          _ThemePreferenceOption(
            preference: AppThemePreference.dark,
            icon: Icons.dark_mode_rounded,
            description: 'Use the graphite workspace theme.',
            selected: controller.preference == AppThemePreference.dark,
            onSelect: () => controller.select(AppThemePreference.dark),
          ),
        ],
      ),
    );
  }
}

class _ThemePreferenceOption extends StatelessWidget {
  const _ThemePreferenceOption({
    required this.preference,
    required this.icon,
    required this.description,
    required this.selected,
    required this.onSelect,
  });

  final AppThemePreference preference;
  final IconData icon;
  final String description;
  final bool selected;
  final Future<void> Function() onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final accent = preference == AppThemePreference.dark
        ? tokens.brandAccent
        : preference == AppThemePreference.light
        ? tokens.source
        : tokens.notes;

    return Semantics(
      button: true,
      selected: selected,
      label: '${preference.label} display mode${selected ? ', selected' : ''}',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onSelect,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: selected ? 0.2 : 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: accent, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preference.label,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        description,
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 12.5,
                          height: 1.28,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? accent : tokens.textMuted,
                  size: 23,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
