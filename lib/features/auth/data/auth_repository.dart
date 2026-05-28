import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthRepository {
  const AuthRepository();

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    await supabaseClient.auth.signInWithPassword(
      email: email,
      password: password,
    );
    await _ensureProfileForCurrentUser();
  }

  Future<void> signUp({
    required String email,
    required String password,
  }) async {
    await supabaseClient.auth.signUp(
      email: email,
      password: password,
    );
    await _ensureProfileForCurrentUser();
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

  Future<Map<String, dynamic>?> loadCurrentProfile() async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) return null;

    final data = await supabaseClient
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    if (data == null) {
      await _ensureProfileForCurrentUser();
      return supabaseClient.from('profiles').select().eq('id', user.id).single();
    }

    return data;
  }

  Future<void> _ensureProfileForCurrentUser() async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) return;

    await supabaseClient.from('profiles').upsert({
      'id': user.id,
      'email': user.email,
      'display_name':
          user.userMetadata?['display_name'] ?? user.userMetadata?['full_name'],
    });
  }
}
