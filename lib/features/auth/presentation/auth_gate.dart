import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/auth/data/auth_repository.dart';
import 'package:nexus/features/auth/presentation/auth_screen.dart';
import 'package:nexus/features/maps/presentation/main_map_screen.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';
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
    final tokens = context.nexusTokens;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: tokens.authBackgroundGradient),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: tokens.surface.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: tokens.border),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 74,
                      height: 74,
                      child: SvgPicture.asset(
                        'assets/branding/paladia_mark.svg',
                        colorFilter: ColorFilter.mode(
                          tokens.textPrimary,
                          BlendMode.srcIn,
                        ),
                        semanticsLabel: 'Paladia',
                      ),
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
                    const SizedBox(height: 10),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 22),
                    NexusMorphLoader(
                      size: NexusLoaderSize.lg,
                      color: tokens.brandAccent,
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
