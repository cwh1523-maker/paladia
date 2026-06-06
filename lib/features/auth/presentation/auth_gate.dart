import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/features/auth/data/auth_repository.dart';
import 'package:nexus/features/auth/presentation/auth_screen.dart';
import 'package:nexus/features/maps/presentation/main_map_screen.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final authRepository = const AuthRepository();

    return StreamBuilder<Session?>(
      stream: Supabase.instance.client.auth.onAuthStateChange.map(
        (authState) => authState.session,
      ),
      initialData: Supabase.instance.client.auth.currentSession,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AuthBootstrapScreen(
            message: 'Checking your session...',
          );
        }

        final session = snapshot.data;

        if (session != null) {
          return FutureBuilder<ProfileModel?>(
            future: authRepository.ensureCurrentProfile(),
            builder: (context, profileSnapshot) {
              if (profileSnapshot.connectionState == ConnectionState.waiting) {
                return const _AuthBootstrapScreen(
                  message: 'Restoring your workspace...',
                );
              }

              return const MainMapScreen();
            },
          );
        }

        return const AuthScreen();
      },
    );
  }
}

class _AuthBootstrapScreen extends StatelessWidget {
  const _AuthBootstrapScreen({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppTheme.darkCanvas,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: AppTheme.authBackgroundGradient),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryAccent.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.account_tree_rounded,
                        color: AppTheme.primaryAccent,
                        size: 38,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'NEXUS',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                        letterSpacing: 4,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 22),
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
