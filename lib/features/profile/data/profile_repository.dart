import 'package:flutter/foundation.dart';
import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileRepository {
  const ProfileRepository();

  Future<ProfileModel?> loadCurrentProfile() async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) return null;

    final data = await supabaseClient
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();

    if (data == null) {
      return ensureProfileForCurrentUser();
    }

    return ProfileModel.fromMap(data);
  }

  Future<ProfileModel?> ensureProfileForCurrentUser() async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) return null;

    final existingData = await supabaseClient
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();
    final existing = existingData == null
        ? null
        : ProfileModel.fromMap(existingData);

    final payload = buildProfilePayload(
      userId: user.id,
      email: user.email,
      identityDisplayName: _extractIdentityDisplayName(user),
      identityAvatarUrl: _extractIdentityAvatarUrl(user),
      existing: existing,
    );

    final row = await supabaseClient
        .from('profiles')
        .upsert(payload)
        .select()
        .single();

    return ProfileModel.fromMap(row);
  }

  Future<ProfileModel> updateCurrentProfile({
    required String displayName,
    String? avatarUrl,
  }) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) {
      throw StateError('Not authenticated');
    }

    final row = await supabaseClient
        .from('profiles')
        .update({
          'display_name': displayName.trim(),
          'avatar_url': _normalizeOptional(avatarUrl),
        })
        .eq('id', user.id)
        .select()
        .single();

    return ProfileModel.fromMap(row);
  }

  String? currentIdentityAvatarUrl() {
    final user = supabaseClient.auth.currentUser;
    if (user == null) return null;

    return _extractIdentityAvatarUrl(user);
  }

  @visibleForTesting
  static Map<String, dynamic> buildProfilePayload({
    required String userId,
    required String? email,
    required String? identityDisplayName,
    required String? identityAvatarUrl,
    ProfileModel? existing,
  }) {
    return {
      'id': userId,
      'email': _normalizeOptional(email),
      'display_name': _preferExisting(
        existing?.displayName,
        identityDisplayName,
      ),
      'avatar_url': _preferExisting(existing?.avatarUrl, identityAvatarUrl),
    };
  }

  static String? _preferExisting(String? existing, String? fallback) {
    final existingValue = _normalizeOptional(existing);
    if (existingValue != null) {
      return existingValue;
    }
    return _normalizeOptional(fallback);
  }

  static String? _normalizeOptional(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  String? _extractIdentityDisplayName(User user) {
    return _firstMetadataString(user, const [
      'display_name',
      'full_name',
      'name',
    ]);
  }

  String? _extractIdentityAvatarUrl(User user) {
    return _firstMetadataString(user, const [
      'avatar_url',
      'picture',
      'picture_url',
      'profile_image_url',
    ]);
  }

  String? _firstMetadataString(User user, List<String> keys) {
    for (final key in keys) {
      final value = user.userMetadata?[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }

    for (final identity in user.identities ?? const <UserIdentity>[]) {
      final data = identity.identityData;
      if (data == null) continue;
      for (final key in keys) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }
    return null;
  }
}
