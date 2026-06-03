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

    return StreamBuilder<Session?>(
      stream: Supabase.instance.client.auth.onAuthStateChange.map(
        (authState) => authState.session,
      ),
      initialData: Supabase.instance.client.auth.currentSession,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final session = snapshot.data;

        if (session != null) {
          return FutureBuilder<ProfileModel?>(
            future: authRepository.ensureCurrentProfile(),
            builder: (context, profileSnapshot) {
              if (profileSnapshot.connectionState == ConnectionState.waiting) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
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
