import 'dart:io';

import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileAvatarStorageException implements Exception {
  const ProfileAvatarStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ProfileAvatarStorageService {
  const ProfileAvatarStorageService();

  static const String bucketName = 'profile-avatars';
  static const int maxBytes = 5 * 1024 * 1024;

  Future<String> uploadAvatar({
    required File file,
    required String fileName,
  }) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) {
      throw StateError('Not authenticated');
    }

    if (!await file.exists()) {
      throw const ProfileAvatarStorageException(
        'The selected image is no longer available on this device.',
      );
    }

    final size = await file.length();
    if (size > maxBytes) {
      throw const ProfileAvatarStorageException(
        'Choose an image smaller than 5 MB.',
      );
    }

    final contentType = _contentTypeFor(fileName);
    if (contentType == null) {
      throw const ProfileAvatarStorageException(
        'Choose a JPG, PNG, WebP, or GIF image.',
      );
    }

    const objectName = 'avatar';
    final objectPath = '${user.id}/$objectName';

    try {
      await supabaseClient.storage
          .from(bucketName)
          .upload(
            objectPath,
            file,
            fileOptions: FileOptions(
              cacheControl: '60',
              contentType: contentType,
              upsert: true,
            ),
          );
    } catch (_) {
      throw const ProfileAvatarStorageException(
        'Failed to upload the profile photo.',
      );
    }

    final publicUrl = supabaseClient.storage
        .from(bucketName)
        .getPublicUrl(objectPath);
    final version = DateTime.now().toUtc().microsecondsSinceEpoch;
    return '$publicUrl?v=$version';
  }

  String? _contentTypeFor(String fileName) {
    final lower = fileName.toLowerCase().trim();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return null;
  }
}
