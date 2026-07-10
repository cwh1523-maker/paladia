import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';

class LegalDocumentScreen extends StatelessWidget {
  const LegalDocumentScreen({
    super.key,
    required this.title,
    required this.sections,
  });

  final String title;
  final List<LegalSection> sections;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.nexusTokens;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: Text(title), foregroundColor: tokens.textPrimary),
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: tokens.authBackgroundGradient),
        child: SafeArea(
          top: false,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            itemCount: sections.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 18),
            itemBuilder: (context, index) {
              if (index == 0) {
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: tokens.surface.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: tokens.brandSoft.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.shield_outlined,
                          color: tokens.brand,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Review the key points for your Paladia account before continuing back to sign in or sign up.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }

              final section = sections[index - 1];
              return Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: tokens.surface.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: tokens.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.heading,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      section.body,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class LegalSection {
  const LegalSection({required this.heading, required this.body});

  final String heading;
  final String body;
}

const paladiaTermsSections = [
  LegalSection(
    heading: 'Account Use',
    body:
        'Paladia is provided for personal academic and study use. You are responsible for the notes, PDF sources, and study material you upload or type into the app.',
  ),
  LegalSection(
    heading: 'AI Output',
    body:
        'AI-generated maps, quizzes, and slides are study aids. Review generated content before relying on it for assignments, presentations, or exams.',
  ),
  LegalSection(
    heading: 'Acceptable Content',
    body:
        'Do not use Paladia to store unlawful material, violate another person\'s privacy, or submit content you do not have the right to use for your study workflow.',
  ),
  LegalSection(
    heading: 'Student Responsibility',
    body:
        'Paladia can help organize revision material, but you remain responsible for checking source accuracy, citation expectations, and course requirements.',
  ),
];

const paladiaPrivacySections = [
  LegalSection(
    heading: 'Profile and Auth Data',
    body:
        'Paladia stores your sign-in session and profile information so your workspace stays connected to your account.',
  ),
  LegalSection(
    heading: 'Study Workspace Data',
    body:
        'Your notes, tags, maps, quizzes, slides, and saved PDF source records are stored as account-owned study data so they can be reopened later.',
  ),
  LegalSection(
    heading: 'PDF Sources and Studio Outputs',
    body:
        'Saved PDF sources may be reused by Studio to generate quizzes and slides. Generated outputs stay linked to the note they were created from.',
  ),
  LegalSection(
    heading: 'AI Processing',
    body:
        'When you request generation, the relevant note or source text is sent to the Paladia AI backend for processing. Private provider credentials are kept out of the Flutter app.',
  ),
  LegalSection(
    heading: 'Local Preferences',
    body:
        'Some interface preferences, such as graph layout and dismissed hints, stay on the device. They help the app remember local UI choices and are not core study records.',
  ),
  LegalSection(
    heading: 'Technical Detail',
    body:
        'Paladia currently uses Supabase for authentication and stored app data. Local-only UI preferences remain on the device unless a future sync feature is added.',
  ),
];
