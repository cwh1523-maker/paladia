import 'dart:io';

import 'package:path_provider/path_provider.dart';

class NotePdfLocalCachePaths {
  const NotePdfLocalCachePaths._();

  static Future<File> cachedPdfFile(String cacheKey) async {
    final directory = await _ensureDirectory('files');
    return File(
      '${directory.path}${Platform.pathSeparator}${_safeKey(cacheKey)}.pdf',
    );
  }

  static Future<File> parsedCacheFile(String cacheKey) async {
    final directory = await _ensureDirectory('parsed');
    return File(
      '${directory.path}${Platform.pathSeparator}${_safeKey(cacheKey)}.json',
    );
  }

  static Future<File> storePdfCopy({
    required String cacheKey,
    required File sourceFile,
  }) async {
    final cachedFile = await cachedPdfFile(cacheKey);
    await sourceFile.copy(cachedFile.path);
    return cachedFile;
  }

  static Future<void> clearArtifacts(String cacheKey) async {
    final pdfFile = await cachedPdfFile(cacheKey);
    if (await pdfFile.exists()) {
      await pdfFile.delete();
    }

    final parsedFile = await parsedCacheFile(cacheKey);
    if (await parsedFile.exists()) {
      await parsedFile.delete();
    }
  }

  static Future<Directory> _ensureDirectory(String leaf) async {
    final baseDir = await getApplicationSupportDirectory();
    final cacheDir = Directory(
      '${baseDir.path}${Platform.pathSeparator}note_pdf_sources${Platform.pathSeparator}$leaf',
    );
    await cacheDir.create(recursive: true);
    return cacheDir;
  }

  static String _safeKey(String value) {
    return value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }
}
