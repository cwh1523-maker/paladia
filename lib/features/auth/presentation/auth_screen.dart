import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/auth/data/auth_repository.dart';
import 'package:nexus/features/auth/presentation/legal_document_screen.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';
import 'package:nexus/shared/widgets/paladia_mark.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _authRepository = const AuthRepository();
  _SocialProvider? _activeProvider;

  bool get _isLoading => _activeProvider != null;

  Future<void> _openLegalDocument({
    required String title,
    required List<LegalSection> sections,
  }) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            LegalDocumentScreen(title: title, sections: sections),
      ),
    );
  }

  Future<void> _authenticateWithGoogle() async {
    await _authenticate(_SocialProvider.google);
  }

  Future<void> _authenticateWithGitHub() async {
    await _authenticate(_SocialProvider.github);
  }

  Future<void> _authenticate(_SocialProvider provider) async {
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => _activeProvider = provider);

    try {
      switch (provider) {
        case _SocialProvider.google:
          await _authRepository.signInWithGoogle();
        case _SocialProvider.github:
          await _authRepository.signInWithGitHub();
      }
    } on AuthException catch (error) {
      _showAuthenticationError(error.message);
    } catch (error) {
      _showAuthenticationError(
        error is StateError
            ? error.toString().replaceFirst('Bad state: ', '')
            : '${provider.label} sign-in could not be started. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _activeProvider = null);
    }
  }

  void _showAuthenticationError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: context.nexusTokens.danger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.nexusTokens;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: tokens.authBackgroundGradient),
        child: Stack(
          children: [
            const _AuthBackdrop(),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 20,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 40).clamp(
                          0.0,
                          double.infinity,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _BrandHeader(),
                          const SizedBox(height: 28),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Continue to your workspace',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Sign in to keep your notes, maps, and study outputs connected to the same account.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  OutlinedButton(
                                    onPressed: _isLoading
                                        ? null
                                        : _authenticateWithGoogle,
                                    child: _ButtonContent(
                                      isLoading:
                                          _activeProvider ==
                                          _SocialProvider.google,
                                      provider: _SocialProvider.google,
                                      label: 'Continue with Google',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  OutlinedButton(
                                    onPressed: _isLoading
                                        ? null
                                        : _authenticateWithGitHub,
                                    child: _ButtonContent(
                                      isLoading:
                                          _activeProvider ==
                                          _SocialProvider.github,
                                      provider: _SocialProvider.github,
                                      label: 'Continue with GitHub',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _LegalDisclosure(
                            isLoading: _isLoading,
                            onOpenTerms: () => _openLegalDocument(
                              title: 'Terms & Conditions',
                              sections: paladiaTermsSections,
                            ),
                            onOpenPrivacy: () => _openLegalDocument(
                              title: 'Privacy Policy',
                              sections: paladiaPrivacySections,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _SocialProvider {
  google('Google'),
  github('GitHub');

  const _SocialProvider(this.label);

  final String label;
}

class _AuthBackdrop extends StatelessWidget {
  const _AuthBackdrop();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;

    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            left: 24,
            right: 24,
            bottom: 28,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: tokens.source.withValues(alpha: 0.12),
                  ),
                ),
              ),
              child: const SizedBox(height: 1),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.nexusTokens;

    return Column(
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: tokens.brandSoft.withValues(alpha: 0.4),
            shape: BoxShape.circle,
            border: Border.all(color: tokens.brand.withValues(alpha: 0.16)),
          ),
          child: PaladiaMark(size: 38, color: tokens.brand),
        ),
        const SizedBox(height: 18),
        Text(
          'PALADIA',
          style: theme.textTheme.headlineMedium?.copyWith(
            color: tokens.textPrimary,
            letterSpacing: 4,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your visual study workspace.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: tokens.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _LegalDisclosure extends StatelessWidget {
  const _LegalDisclosure({
    required this.isLoading,
    required this.onOpenTerms,
    required this.onOpenPrivacy,
  });

  final bool isLoading;
  final VoidCallback onOpenTerms;
  final VoidCallback onOpenPrivacy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.nexusTokens;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'By continuing, you agree to Paladia’s ',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          TextButton(
            onPressed: isLoading ? null : onOpenTerms,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Terms & Conditions'),
          ),
          Text(
            ' and acknowledge the ',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          TextButton(
            onPressed: isLoading ? null : onOpenPrivacy,
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Privacy Policy.'),
          ),
        ],
      ),
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.isLoading,
    required this.provider,
    required this.label,
  });

  final bool isLoading;
  final _SocialProvider provider;
  final String label;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: NexusMotion.quick,
      child: isLoading
          ? const NexusMorphLoader(
              key: ValueKey('loading'),
              size: NexusLoaderSize.sm,
            )
          : Row(
              key: const ValueKey('label'),
              mainAxisSize: MainAxisSize.min,
              children: [
                _ProviderMark(provider: provider),
                const SizedBox(width: 10),
                Text(label),
              ],
            ),
    );
  }
}

class _ProviderMark extends StatelessWidget {
  const _ProviderMark({required this.provider});

  final _SocialProvider provider;

  @override
  Widget build(BuildContext context) {
    final iconColor = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : Colors.black;

    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 20,
        child: Center(
          child: SvgPicture.asset(
            provider == _SocialProvider.google
                ? 'assets/branding/google_mark.svg'
                : 'assets/branding/github_mark.svg',
            width: 18,
            height: 18,
            colorFilter: provider == _SocialProvider.github
                ? ColorFilter.mode(iconColor, BlendMode.srcIn)
                : null,
          ),
        ),
      ),
    );
  }
}
