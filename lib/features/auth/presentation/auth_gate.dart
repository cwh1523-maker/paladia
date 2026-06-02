import 'package:flutter/material.dart';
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

    // StreamBuilder listens to authentication state changes in real-time
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        // Show a loading spinner while checking the session
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // Check if there is a valid, active session
        final session = snapshot.hasData ? snapshot.data!.session : null;

        if (session != null) {
          return FutureBuilder<ProfileModel?>(
            future: authRepository.ensureCurrentProfile(),
            builder: (context, profileSnapshot) {
              if (profileSnapshot.connectionState == ConnectionState.waiting) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }

              // User is authenticated and profile row exists.
              return const MainMapScreen();
            },
          );
        } else {
          // User is NOT authenticated. Route to the Login Screen
          return const AuthScreen();
        }
      },
    );
  }
}
