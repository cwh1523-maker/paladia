import 'package:flutter/foundation.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthRepository {
  const AuthRepository();

  static const _mobileAuthRedirect = 'com.ben.paladia://login-callback/';
  final ProfileRepository _profileRepository = const ProfileRepository();

  Future<void> signInWithGoogle() async {
    await _signInWithOAuth(
      provider: OAuthProvider.google,
      scopes: 'openid email profile',
      queryParams: const {
        'access_type': 'offline',
        'prompt': 'select_account',
      },
    );
  }

  Future<void> signInWithGitHub() async {
    await _signInWithOAuth(
      provider: OAuthProvider.github,
      scopes: 'read:user user:email',
    );
  }

  Future<void> _signInWithOAuth({
    required OAuthProvider provider,
    required String scopes,
    Map<String, String>? queryParams,
  }) async {
    if (!kIsWeb &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      throw StateError(
        'Social sign-in is currently configured for Android, iOS, and web builds only.',
      );
    }

    await supabaseClient.auth.signInWithOAuth(
      provider,
      redirectTo: kIsWeb ? null : _mobileAuthRedirect,
      scopes: scopes,
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
      queryParams: queryParams,
    );
  }

  Future<void> signOut() {
    return supabaseClient.auth.signOut();
  }

  Future<ProfileModel?> loadCurrentProfile() {
    return _profileRepository.loadCurrentProfile();
  }

  Future<ProfileModel?> ensureCurrentProfile() {
    return _profileRepository.ensureProfileForCurrentUser();
  }
}
