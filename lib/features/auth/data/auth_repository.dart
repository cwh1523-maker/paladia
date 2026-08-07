import 'package:flutter/foundation.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthRepository {
  const AuthRepository();

  static const _mobileAuthRedirect = 'com.ben.paladia://login-callback/';
  final ProfileRepository _profileRepository = const ProfileRepository();

  Future<void> signIn({required String email, required String password}) async {
    await supabaseClient.auth.signInWithPassword(
      email: email,
      password: password,
    );
    await _profileRepository.ensureProfileForCurrentUser();
  }

  /// Returns true when Supabase requires the person to confirm their email
  /// before a session can be created.
  Future<bool> signUp({required String email, required String password}) async {
    final response = await supabaseClient.auth.signUp(
      email: email,
      password: password,
      emailRedirectTo: _mobileAuthRedirect,
    );

    if (response.session != null) {
      await _profileRepository.ensureProfileForCurrentUser();
    }

    return response.session == null;
  }

  Future<void> resendSignUpConfirmation({required String email}) {
    return supabaseClient.auth.resend(
      type: OtpType.signup,
      email: email,
      emailRedirectTo: _mobileAuthRedirect,
    );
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
      redirectTo: kIsWeb ? null : _mobileAuthRedirect,
      scopes: 'openid email profile',
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
      queryParams: const {'access_type': 'offline', 'prompt': 'select_account'},
    );
  }

  Future<void> sendPasswordResetCode({required String email}) {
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

  Future<void> updatePassword({required String newPassword}) async {
    await supabaseClient.auth.updateUser(UserAttributes(password: newPassword));
    await signOut();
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
