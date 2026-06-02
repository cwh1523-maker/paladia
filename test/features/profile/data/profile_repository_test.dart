import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';

void main() {
  group('ProfileRepository.buildProfilePayload', () {
    const now = '2026-06-02T00:00:00.000Z';

    ProfileModel existingProfile({
      String? displayName,
      String? avatarUrl,
      String? email,
    }) {
      return ProfileModel.fromMap({
        'id': 'user-1',
        'email': email ?? 'existing@example.com',
        'display_name': displayName,
        'avatar_url': avatarUrl,
        'created_at': now,
        'updated_at': now,
      });
    }

    test('preserves edited profile fields over identity metadata', () {
      final payload = ProfileRepository.buildProfilePayload(
        userId: 'user-1',
        email: 'fresh@example.com',
        identityDisplayName: 'Google Name',
        identityAvatarUrl: 'https://google/avatar.png',
        existing: existingProfile(
          displayName: 'Custom App Name',
          avatarUrl: 'https://app/avatar.png',
        ),
      );

      expect(payload['email'], 'fresh@example.com');
      expect(payload['display_name'], 'Custom App Name');
      expect(payload['avatar_url'], 'https://app/avatar.png');
    });

    test('backfills missing editable fields from identity metadata', () {
      final payload = ProfileRepository.buildProfilePayload(
        userId: 'user-1',
        email: 'fresh@example.com',
        identityDisplayName: 'Google Name',
        identityAvatarUrl: 'https://google/avatar.png',
        existing: existingProfile(
          displayName: '',
          avatarUrl: null,
        ),
      );

      expect(payload['display_name'], 'Google Name');
      expect(payload['avatar_url'], 'https://google/avatar.png');
    });

    test('normalizes empty strings to null', () {
      final payload = ProfileRepository.buildProfilePayload(
        userId: 'user-1',
        email: '   ',
        identityDisplayName: '   ',
        identityAvatarUrl: '',
        existing: null,
      );

      expect(payload['email'], isNull);
      expect(payload['display_name'], isNull);
      expect(payload['avatar_url'], isNull);
    });
  });
}
