import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/auth/data/auth_repository.dart';
import 'package:pinput/pinput.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum ResetStep { email, otp, newPassword }

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _authRepository = const AuthRepository();
  final _formKey = GlobalKey<FormState>();

  ResetStep _currentStep = ResetStep.email;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _hasVerifiedRecoveryCode = false;
  bool _passwordResetCompleted = false;

  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_currentStep == ResetStep.email && !_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _isLoading = true);

    try {
      await _authRepository.sendPasswordResetCode(
        email: _emailController.text.trim(),
      );
      if (mounted) {
        setState(() => _currentStep = ResetStep.otp);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('6-digit code sent to your email.'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
    } on AuthException catch (e) {
      if (mounted) _showError(e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _verifyCode() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      await _authRepository.verifyRecoveryCode(
        email: _emailController.text.trim(),
        token: _otpController.text.trim(),
      );

      if (mounted) {
        setState(() {
          _currentStep = ResetStep.newPassword;
          _hasVerifiedRecoveryCode = true;
        });
      }
    } on AuthException catch (_) {
      if (mounted) _showError('Invalid or expired code. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updatePassword() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      await _authRepository.updatePassword(
        newPassword: _passwordController.text.trim(),
      );

      if (mounted) {
        _passwordResetCompleted = true;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password updated. Sign in with your new password.'),
            backgroundColor: AppTheme.success,
          ),
        );
        Navigator.pop(context);
      }
    } on AuthException catch (e) {
      if (mounted) _showError(e.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppTheme.error),
    );
  }

  void _goToStep(ResetStep step) {
    if (_isLoading) return;
    setState(() => _currentStep = step);
  }

  Future<void> _cleanupRecoverySessionIfNeeded() async {
    if (!_hasVerifiedRecoveryCode || _passwordResetCompleted) {
      return;
    }

    await _authRepository.signOut();
    _hasVerifiedRecoveryCode = false;
  }

  Future<bool> _handleExit() async {
    if (_isLoading) {
      return false;
    }

    await _cleanupRecoverySessionIfNeeded();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.nexusTokens;
    final shouldInterceptPop =
        _isLoading || (_hasVerifiedRecoveryCode && !_passwordResetCompleted);

    return PopScope(
      canPop: !shouldInterceptPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) {
          return;
        }

        final navigator = Navigator.of(context);
        final canLeave = await _handleExit();
        if (!mounted || !canLeave) {
          return;
        }

        navigator.pop();
      },
      child: Scaffold(
        backgroundColor: tokens.canvas,
        appBar: AppBar(
          foregroundColor: tokens.textPrimary,
          title: const Text('Reset password'),
        ),
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: tokens.authBackgroundGradient),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Recover your account without leaving the flow.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Form(
                        key: _formKey,
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _StepProgress(currentStep: _currentStep),
                              const SizedBox(height: 24),
                              _buildCurrentStep(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStep() {
    switch (_currentStep) {
      case ResetStep.email:
        return _buildEmailStep();
      case ResetStep.otp:
        return _buildOtpStep();
      case ResetStep.newPassword:
        return _buildNewPasswordStep();
    }
  }

  Widget _buildEmailStep() {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepHeader(
          icon: Icons.mail_lock_outlined,
          title: 'Send a recovery code',
          subtitle:
              'Enter the email tied to your Nexus account. We will send a 6-digit verification code.',
        ),
        const SizedBox(height: 24),
        TextFormField(
          controller: _emailController,
          decoration: const InputDecoration(
            labelText: 'Email address',
            prefixIcon: Icon(Icons.alternate_email_rounded),
            helperText: 'Use the same email you sign in with.',
          ),
          validator: (value) {
            if (value == null || value.isEmpty || !value.contains('@')) {
              return 'Enter a valid email';
            }
            return null;
          },
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _isLoading ? null : _sendCode,
          child: _ResetButtonContent(
            isLoading: _isLoading,
            label: 'Send reset code',
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'This does not change your password yet.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      ],
    );
  }

  Widget _buildOtpStep() {
    final theme = Theme.of(context);
    final tokens = context.nexusTokens;
    const borderRadius = BorderRadius.all(Radius.circular(16));

    final defaultPinTheme = PinTheme(
      width: 44,
      height: 58,
      textStyle: theme.textTheme.titleLarge?.copyWith(
        fontSize: 22,
        color: tokens.textPrimary,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border.all(color: tokens.border),
        borderRadius: borderRadius,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepHeader(
          icon: Icons.mark_email_read_outlined,
          title: 'Check your email',
          subtitle: 'Enter the code sent to ${_emailController.text.trim()}.',
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _goToStep(ResetStep.email),
            child: const Text('Change email'),
          ),
        ),
        const SizedBox(height: 10),
        Pinput(
          length: 6,
          controller: _otpController,
          defaultPinTheme: defaultPinTheme,
          focusedPinTheme: defaultPinTheme.copyDecorationWith(
            border: Border.all(color: AppTheme.primaryAccentStrong, width: 1.5),
          ),
          submittedPinTheme: defaultPinTheme.copyDecorationWith(
            color: AppTheme.primaryAccent.withValues(alpha: 0.24),
          ),
          validator: (value) => value == null || value.length != 6
              ? 'Enter the 6-digit code'
              : null,
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _isLoading ? null : _verifyCode,
          child: _ResetButtonContent(
            isLoading: _isLoading,
            label: 'Verify code',
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Did not receive it yet?',
                style: theme.textTheme.bodyMedium,
              ),
              TextButton(
                onPressed: _isLoading ? null : _sendCode,
                child: const Text('Resend email'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNewPasswordStep() {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHeader(
          icon: Icons.shield_outlined,
          title: 'Set a new password',
          subtitle:
              'Create a new password to secure your account and get back into your workspace.',
        ),
        const SizedBox(height: 24),
        TextFormField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          decoration: InputDecoration(
            labelText: 'New password',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            helperText: 'Use at least 6 characters.',
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Enter a new password';
            }
            if (value.length < 6) {
              return 'Must be at least 6 characters';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _confirmPasswordController,
          obscureText: _obscurePassword,
          decoration: const InputDecoration(
            labelText: 'Confirm password',
            prefixIcon: Icon(Icons.verified_user_outlined),
          ),
          validator: (value) {
            if (value != _passwordController.text) {
              return 'Passwords do not match';
            }
            return null;
          },
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _isLoading ? null : _updatePassword,
          child: _ResetButtonContent(
            isLoading: _isLoading,
            label: 'Update password',
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'After this, sign in normally with the new password.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _StepProgress extends StatelessWidget {
  const _StepProgress({required this.currentStep});

  final ResetStep currentStep;

  @override
  Widget build(BuildContext context) {
    final steps = [
      (ResetStep.email, 'Email'),
      (ResetStep.otp, 'Verify'),
      (ResetStep.newPassword, 'Password'),
    ];
    final tokens = context.nexusTokens;

    return Row(
      children: steps.map((step) {
        final isActive = step.$1 == currentStep;
        final isReached = step.$1.index <= currentStep.index;

        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: step == steps.last ? 0 : 8),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: isActive
                    ? AppTheme.primaryAccent
                    : isReached
                    ? AppTheme.primaryAccent.withValues(alpha: 0.22)
                    : tokens.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isReached
                      ? AppTheme.primaryAccentStrong.withValues(alpha: 0.5)
                      : tokens.border,
                ),
              ),
              child: Text(
                step.$2,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.nexusTokens;

    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppTheme.primaryAccent.withValues(alpha: 0.3),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: tokens.textPrimary, size: 30),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _ResetButtonContent extends StatelessWidget {
  const _ResetButtonContent({required this.isLoading, required this.label});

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
