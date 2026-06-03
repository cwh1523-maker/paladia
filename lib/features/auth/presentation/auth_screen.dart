import 'package:flutter/material.dart';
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
        builder: (context) => LegalDocumentScreen(
          title: title,
          sections: sections,
        ),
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
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
            SizedBox(width: 10),
            Text('Action Required'),
          ],
        ),
        content: const Text(
          'You must read and agree to the Terms & Conditions before creating an account.',
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text(
              'Okay',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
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
          SnackBar(content: Text(error.message), backgroundColor: Colors.redAccent),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('An unexpected error occurred'), backgroundColor: Colors.redAccent),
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
          SnackBar(content: Text(error.message), backgroundColor: Colors.redAccent),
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
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.account_tree_rounded, size: 80, color: Theme.of(context).primaryColor),
                const SizedBox(height: 16),
                const Text('NEXUS', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: 2.0)),
                const Text('Visual Sensemaker', style: TextStyle(fontSize: 16, color: Colors.grey)),
                const SizedBox(height: 48),

                Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 400),
                    curve: Curves.fastOutSlowIn,
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              _isLoginMode ? 'Welcome Back' : 'Create your Account',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),

                            TextFormField(
                              controller: _emailController,
                              decoration: InputDecoration(
                                labelText: 'Email',
                                prefixIcon: const Icon(Icons.email_outlined),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              keyboardType: TextInputType.emailAddress,
                              validator: (value) {
                                if (value == null || value.isEmpty) return 'Email is required';
                                if (!value.contains('@')) return 'Please enter a valid email';
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),

                            TextFormField(
                              controller: _passwordController,
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  icon: Icon(_obscurePassword ? Icons.visibility_off : Icons.visibility),
                                  onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                ),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              obscureText: _obscurePassword,
                              validator: (value) {
                                if (value == null || value.isEmpty) return 'Password is required';
                                if (!_isLoginMode && value.length < 6) return 'Password must be at least 6 characters';
                                return null;
                              },
                            ),

                            if (!_isLoginMode) ...[
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _confirmPasswordController,
                                decoration: InputDecoration(
                                  labelText: 'Confirm Password',
                                  prefixIcon: const Icon(Icons.lock_reset),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                obscureText: _obscurePassword,
                                validator: (value) {
                                  if (value == null || value.isEmpty) return 'Please confirm your password';
                                  if (value != _passwordController.text) return 'Passwords do not match';
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),

                              Row(
                                children: [
                                  Checkbox(
                                    value: _acceptedTerms,
                                    onChanged: (value) {
                                      setState(() => _acceptedTerms = value ?? false);
                                    },
                                    activeColor: Theme.of(context).primaryColor,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                  ),
                                  Expanded(
                                    child: Wrap(
                                      children: [
                                        const Text(
                                          'I agree to the ',
                                          style: TextStyle(color: Colors.grey, fontSize: 14),
                                        ),
                                        GestureDetector(
                                          onTap: () => _openLegalDocument(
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
                                          child: Text(
                                            'Terms & Conditions',
                                            style: TextStyle(
                                              color: Theme.of(context).primaryColor,
                                              fontWeight: FontWeight.bold,
                                              decoration: TextDecoration.underline,
                                            ),
                                          ),
                                        ),
                                        const Text(
                                          ' and ',
                                          style: TextStyle(color: Colors.grey, fontSize: 14),
                                        ),
                                        GestureDetector(
                                          onTap: () => _openLegalDocument(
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
                                          child: Text(
                                            'Privacy Policy',
                                            style: TextStyle(
                                              color: Theme.of(context).primaryColor,
                                              fontWeight: FontWeight.bold,
                                              decoration: TextDecoration.underline,
                                            ),
                                          ),
                                        ),
                                        const Text(
                                          '.',
                                          style: TextStyle(color: Colors.grey, fontSize: 14),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],

                            if (_isLoginMode)
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (context) => const ForgotPasswordScreen()),
                                    );
                                  },
                                  child: const Text('Forgot Password?'),
                                ),
                              )
                            else
                              const SizedBox(height: 24),

                            _isLoading
                                ? const Center(child: CircularProgressIndicator())
                                : ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _authenticate,
                              child: Text(_isLoginMode ? 'Sign In' : 'Sign Up', style: const TextStyle(fontSize: 16)),
                            ),

                            const SizedBox(height: 16),
                            const Divider(),
                            const SizedBox(height: 16),

                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.g_mobiledata, size: 28),
                              label: const Text('Continue with Google'),
                              onPressed: _isLoading ? null : _authenticateWithGoogle,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _isLoginMode ? "Don't have an account?" : "Already have an account?",
                      style: const TextStyle(color: Colors.grey, fontSize: 15),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _isLoginMode = !_isLoginMode;
                          if (_isLoginMode) {
                            _confirmPasswordController.clear();
                            _acceptedTerms = false;
                          }
                          _formKey.currentState?.reset();
                        });
                      },
                      child: Text(
                        _isLoginMode ? "Sign up" : "Sign in",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
