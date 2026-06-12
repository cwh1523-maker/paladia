import 'dart:io';

import 'package:nexus/core/supabase/supabase_client_provider.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/note_pdf_local_cache_paths.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NotePdfStorageException implements Exception {
  const NotePdfStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NotePdfStorageService {
  const NotePdfStorageService();

  static const String bucketName = 'note-pdf-sources';

  Future<NotePdfSourceRef> uploadSource({
    required File file,
    required String fileName,
    int? pageCount,
    String? noteId,
    void Function(String message)? onProgress,
  }) async {
    final user = supabaseClient.auth.currentUser;
    if (user == null) {
      throw StateError('Not authenticated');
    }

    final normalizedFileName = fileName.trim();
    if (normalizedFileName.isEmpty) {
      throw const NotePdfStorageException('The PDF source name is missing.');
    }

    if (!await file.exists()) {
      throw const NotePdfStorageException(
        'The selected PDF is no longer available on this device.',
      );
    }

    final objectPath = _buildObjectPath(
      userId: user.id,
      noteId: noteId,
      fileName: normalizedFileName,
    );

    onProgress?.call(
      'Uploading PDF source to secure storage...\n${_compactFileName(normalizedFileName)}',
    );

    try {
      await supabaseClient.storage
          .from(bucketName)
          .upload(
            objectPath,
            file,
            fileOptions: const FileOptions(
              cacheControl: '3600',
              contentType: 'application/pdf',
              upsert: false,
            ),
          );
    } catch (_) {
      throw const NotePdfStorageException(
        'Failed to upload the PDF source to storage.',
      );
    }

    return NotePdfSourceRef(
      bucket: bucketName,
      path: objectPath,
      fileName: normalizedFileName,
      pageCount: pageCount,
    );
  }

  Future<File> downloadSourceToCache(
    NotePdfSourceRef source, {
    void Function(String message)? onProgress,
  }) async {
    final cacheFile = await NotePdfLocalCachePaths.cachedPdfFile(source.path);
    if (await cacheFile.exists()) {
      onProgress?.call(
        'Using saved local PDF copy...\n${_compactFileName(source.fileName)}',
      );
      return cacheFile;
    }

    onProgress?.call(
      'Loading saved PDF source...\n${_compactFileName(source.fileName)}',
    );

    try {
      final bytes = await supabaseClient.storage
          .from(source.bucket)
          .download(source.path, queryParams: {'download': source.fileName});
      await cacheFile.writeAsBytes(bytes, flush: true);
      return cacheFile;
    } catch (_) {
      throw const NotePdfStorageException(
        'Failed to download the saved PDF source.',
      );
    }
  }

  Future<void> deleteStoredSource({
    required String bucket,
    required String path,
  }) async {
    try {
      await supabaseClient.storage.from(bucket).remove([path]);
    } catch (_) {
      throw const NotePdfStorageException(
        'Failed to remove the PDF source from storage.',
      );
    } finally {
      try {
        await NotePdfLocalCachePaths.clearArtifacts(path);
      } catch (_) {
        // Best-effort local cleanup only.
      }
    }
  }

  String _buildObjectPath({
    required String userId,
    required String? noteId,
    required String fileName,
  }) {
    final safeFileName = _sanitizeFileName(fileName);
    final noteSegment = (noteId == null || noteId.trim().isEmpty)
        ? 'drafts'
        : noteId.trim();
    final timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    return '$userId/$noteSegment/${timestamp}_$safeFileName';
  }

  String _sanitizeFileName(String fileName) {
    final sanitized = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final collapsed = sanitized.replaceAll(RegExp(r'_+'), '_');
    return collapsed.isEmpty ? 'source.pdf' : collapsed;
  }

  String _compactFileName(String fileName) {
    const maxLength = 44;
    if (fileName.length <= maxLength) {
      return fileName;
    }

    final dotIndex = fileName.lastIndexOf('.');
    final extension = dotIndex > 0 ? fileName.substring(dotIndex) : '';
    final baseName = dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
    final prefixLength = extension.isEmpty ? 32 : 26;
    final suffixLength = extension.isEmpty ? 8 : 6;
    final safePrefixLength = prefixLength.clamp(0, baseName.length);
    final safeSuffixLength = suffixLength.clamp(
      0,
      baseName.length - safePrefixLength,
    );

    final prefix = baseName.substring(0, safePrefixLength);
    final suffix = safeSuffixLength == 0
        ? ''
        : baseName.substring(baseName.length - safeSuffixLength);

    return '$prefix...$suffix$extension';
  }
}
