import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/auth/data/auth_repository.dart';
import 'package:nexus/features/auth/presentation/forgot_password_screen.dart';
import 'package:nexus/features/auth/presentation/legal_document_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _authRepository = const AuthRepository();
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _isLoginMode = true;
  bool _obscurePassword = true;
  bool _acceptedTerms = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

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

  bool _canProceedWithAccountCreation() {
    if (_isLoginMode || _acceptedTerms) {
      return true;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.darkPanelRaised,
        title: const Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: AppTheme.secondaryAccent,
              size: 28,
            ),
            SizedBox(width: 10),
            Expanded(child: Text('Agreement needed')),
          ],
        ),
        content: const Text(
          'Please review and accept the Terms and Privacy Policy before creating an account.',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Okay'),
          ),
        ],
      ),
    );

    return false;
  }

  Future<void> _authenticate() async {
    ScaffoldMessenger.of(context).clearSnackBars();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (!_canProceedWithAccountCreation()) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text.trim();

      if (_isLoginMode) {
        await _authRepository.signIn(email: email, password: password);
      } else {
        await _authRepository.signUp(email: email, password: password);
      }
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('An unexpected error occurred. Please try again.'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _authenticateWithGoogle() async {
    ScaffoldMessenger.of(context).clearSnackBars();

    if (!_canProceedWithAccountCreation()) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      await _authRepository.signInWithGoogle();
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is StateError
                  ? error.toString().replaceFirst('Bad state: ', '')
                  : 'Google Sign-In could not be started. Check Supabase redirect configuration.',
            ),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _toggleMode() {
    setState(() {
      _isLoginMode = !_isLoginMode;
      _obscurePassword = true;
      if (_isLoginMode) {
        _confirmPasswordController.clear();
        _acceptedTerms = false;
      }
      _formKey.currentState?.reset();
    });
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
                          _BrandHeader(isLoginMode: _isLoginMode),
                          const SizedBox(height: 28),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Form(
                                key: _formKey,
                                child: AnimatedSize(
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.primaryAccent
                                              .withValues(alpha: 0.35),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          _isLoginMode
                                              ? 'Secure sign in'
                                              : 'Create your study workspace',
                                          textAlign: TextAlign.center,
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                                color: tokens.textPrimary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      Text(
                                        _isLoginMode
                                            ? 'Welcome back'
                                            : 'Create your account',
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.titleLarge,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _isLoginMode
                                            ? 'Open your notes, maps, and profile with the same trusted account.'
                                            : 'Save your notes, generate maps, and come back to the same workspace later.',
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                      const SizedBox(height: 24),
                                      TextFormField(
                                        controller: _emailController,
                                        decoration: const InputDecoration(
                                          labelText: 'Email address',
                                          prefixIcon: Icon(
                                            Icons.alternate_email_rounded,
                                          ),
                                        ),
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        textInputAction: TextInputAction.next,
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return 'Email is required';
                                          }
                                          if (!value.contains('@')) {
                                            return 'Please enter a valid email';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        controller: _passwordController,
                                        decoration: InputDecoration(
                                          labelText: 'Password',
                                          prefixIcon: const Icon(
                                            Icons.lock_outline_rounded,
                                          ),
                                          suffixIcon: IconButton(
                                            icon: Icon(
                                              _obscurePassword
                                                  ? Icons
                                                        .visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                            ),
                                            onPressed: () => setState(
                                              () => _obscurePassword =
                                                  !_obscurePassword,
                                            ),
                                          ),
                                        ),
                                        obscureText: _obscurePassword,
                                        textInputAction: _isLoginMode
                                            ? TextInputAction.done
                                            : TextInputAction.next,
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return 'Password is required';
                                          }
                                          if (!_isLoginMode &&
                                              value.length < 6) {
                                            return 'Password must be at least 6 characters';
                                          }
                                          return null;
                                        },
                                      ),
                                      if (!_isLoginMode) ...[
                                        const SizedBox(height: 16),
                                        TextFormField(
                                          controller:
                                              _confirmPasswordController,
                                          decoration: const InputDecoration(
                                            labelText: 'Confirm password',
                                            prefixIcon: Icon(
                                              Icons.verified_user_outlined,
                                            ),
                                            helperText:
                                                'Use the same password to confirm your account setup.',
                                          ),
                                          obscureText: _obscurePassword,
                                          textInputAction: TextInputAction.done,
                                          validator: (value) {
                                            if (value == null ||
                                                value.isEmpty) {
                                              return 'Please confirm your password';
                                            }
                                            if (value !=
                                                _passwordController.text) {
                                              return 'Passwords do not match';
                                            }
                                            return null;
                                          },
                                        ),
                                        const SizedBox(height: 18),
                                        _buildConsentBlock(theme),
                                      ] else ...[
                                        const SizedBox(height: 8),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton(
                                            onPressed: () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      const ForgotPasswordScreen(),
                                                ),
                                              );
                                            },
                                            child: const Text(
                                              'Forgot password?',
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 12),
                                      ElevatedButton(
                                        onPressed: _isLoading
                                            ? null
                                            : _authenticate,
                                        child: _ButtonContent(
                                          isLoading: _isLoading,
                                          label: _isLoginMode
                                              ? 'Sign in'
                                              : 'Create account',
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Divider(
                                              color: tokens.border
                                                  .withValues(alpha: 0.9),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                            child: Text(
                                              'or',
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                    color: tokens.textMuted,
                                                  ),
                                            ),
                                          ),
                                          Expanded(
                                            child: Divider(
                                              color: tokens.border
                                                  .withValues(alpha: 0.9),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
                                      OutlinedButton(
                                        onPressed: _isLoading
                                            ? null
                                            : _authenticateWithGoogle,
                                        child: const Text(
                                          'Continue with Google',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.surface.withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: tokens.border),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _isLoginMode
                                      ? "Don't have an account yet?"
                                      : 'Already have an account?',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: tokens.textSecondary,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _isLoading ? null : _toggleMode,
                                  child: Text(
                                    _isLoginMode ? 'Sign up' : 'Sign in',
                                  ),
                                ),
                              ],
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

  Widget _buildConsentBlock(ThemeData theme) {
    final tokens = context.nexusTokens;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.surfaceTint.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: _acceptedTerms,
                onChanged: (value) {
                  setState(() => _acceptedTerms = value ?? false);
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Agree before continuing',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Review the account use terms and privacy policy before your workspace is created.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton(
                onPressed: () => _openLegalDocument(
                  title: 'Terms & Conditions',
                  sections: const [
                    LegalSection(
                      heading: 'Account Use',
                      body:
                          'Nexus is provided for personal academic and study use. You are responsible for the notes and source material you upload or type into the app.',
                    ),
                    LegalSection(
                      heading: 'AI Output',
                      body:
                          'Generated maps and explanations are assistive study outputs. They should support your learning, not replace your own review and judgement for coursework or factual accuracy.',
                    ),
                    LegalSection(
                      heading: 'Acceptable Content',
                      body:
                          'Do not use Nexus to store unlawful material, violate another person\'s privacy, or submit content you do not have the right to use for your study workflow.',
                    ),
                  ],
                ),
                child: const Text('Terms & Conditions'),
              ),
              OutlinedButton(
                onPressed: () => _openLegalDocument(
                  title: 'Privacy Policy',
                  sections: const [
                    LegalSection(
                      heading: 'Profile and Auth Data',
                      body:
                          'Nexus stores your authentication session and profile information through Supabase so your account, notes, and maps remain tied to your user identity.',
                    ),
                    LegalSection(
                      heading: 'Notes and Maps',
                      body:
                          'Your notes, generated maps, and related graph data are stored as user-owned records. Nexus uses this data to render your workspace and reopen it later.',
                    ),
                    LegalSection(
                      heading: 'AI Processing',
                      body:
                          'When you request map generation, the active note content is sent to the Nexus AI backend for validation and processing. Private AI credentials are kept off the Flutter client.',
                    ),
                  ],
                ),
                child: const Text('Privacy Policy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
            top: 0,
            left: 0,
            right: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: tokens.brand.withValues(alpha: 0.08),
                  ),
                ),
              ),
              child: const SizedBox(height: 112),
            ),
          ),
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
  const _BrandHeader({required this.isLoginMode});

  final bool isLoginMode;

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
          child: Icon(
            Icons.account_tree_rounded,
            size: 38,
            color: tokens.brand,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'NEXUS',
          style: theme.textTheme.headlineMedium?.copyWith(
            color: tokens.textPrimary,
            letterSpacing: 4,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          isLoginMode
              ? 'Return to your visual study workspace.'
              : 'Create a home for your notes and maps.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: tokens.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({required this.isLoading, required this.label});

  final bool isLoading;
  final String label;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: isLoading
          ? const SizedBox(
              key: ValueKey('loading'),
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            )
          : Text(key: const ValueKey('label'), label),
    );
  }
}
