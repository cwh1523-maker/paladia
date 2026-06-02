import 'package:flutter/foundation.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class AuthRepository {
  const AuthRepository();

  static const _mobileOAuthRedirect = 'io.supabase.flutter://login-callback/';
  final ProfileRepository _profileRepository = const ProfileRepository();

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    await supabaseClient.auth.signInWithPassword(
      email: email,
      password: password,
    );
    await _profileRepository.ensureProfileForCurrentUser();
  }

  Future<void> signUp({
    required String email,
    required String password,
  }) async {
    await supabaseClient.auth.signUp(
      email: email,
      password: password,
    );
    await _profileRepository.ensureProfileForCurrentUser();
  }

  Future<void> signInWithGoogle() async {
    if (!kIsWeb &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      throw StateError(
        'Google Sign-In is currently configured for Android, iOS, and web builds only.',
      );
    }

    await supabaseClient.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? null : _mobileOAuthRedirect,
      authScreenLaunchMode:
          kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      queryParams: const {
        'access_type': 'offline',
        'prompt': 'select_account',
      },
    );
  }

  Future<void> sendPasswordResetCode({
    required String email,
  }) {
    return supabaseClient.auth.resetPasswordForEmail(email);
  }

  Future<void> verifyRecoveryCode({
    required String email,
    required String token,
  }) {
    return supabaseClient.auth.verifyOTP(
      email: email,
      token: token,
      type: OtpType.recovery,
    );
  }

  Future<void> updatePassword({
    required String newPassword,
  }) async {
    await supabaseClient.auth.updateUser(
      UserAttributes(password: newPassword),
    );
    await supabaseClient.auth.signOut();
  }

  Future<ProfileModel?> loadCurrentProfile() {
    return _profileRepository.loadCurrentProfile();
  }

  Future<ProfileModel?> ensureCurrentProfile() {
    return _profileRepository.ensureProfileForCurrentUser();
  }
}
