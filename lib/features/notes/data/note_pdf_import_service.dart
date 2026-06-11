import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf_text/pdf_text.dart';

class NotePdfPage {
  const NotePdfPage({required this.number, required this.text});

  final int number;
  final String text;

  int get wordCount {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }
}

class NotePdfImportResult {
  const NotePdfImportResult({
    required this.fileName,
    required this.localFilePath,
    required this.pageCount,
    required this.extractedText,
    required this.pages,
  });

  final String fileName;
  final String localFilePath;
  final int pageCount;
  final String extractedText;
  final List<NotePdfPage> pages;

  int get wordCount {
    final trimmed = extractedText.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }

  int get nonEmptyPageCount {
    return pages.where((page) => page.text.trim().isNotEmpty).length;
  }
}

class NotePdfImportService {
  const NotePdfImportService();

  Future<NotePdfImportResult?> importFromPicker({
    void Function(String message)? onProgress,
  }) async {
    onProgress?.call('Opening the PDF picker...');
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      allowMultiple: false,
    );

    if (picked == null || picked.files.isEmpty) {
      return null;
    }

    final file = picked.files.single;
    final path = file.path;
    if (path == null || path.trim().isEmpty) {
      throw const NotePdfImportException(
        'The selected PDF could not be opened on this device.',
      );
    }

    return importFromPath(
      fileName: file.name,
      path: path,
      onProgress: onProgress,
    );
  }

  Future<NotePdfImportResult> importFromPath({
    required String fileName,
    required String path,
    void Function(String message)? onProgress,
  }) async {
    final compactFileName = _compactFileName(fileName);
    onProgress?.call('Reading selected PDF...\n$compactFileName');
    try {
      final document = await PDFDoc.fromPath(path);
      final totalPages = document.length;
      onProgress?.call(
        'Loaded $totalPages pages.\n$compactFileName\nExtracting readable text now. Larger PDFs can take a little longer on mobile.',
      );
      final pages = <NotePdfPage>[];
      for (var index = 0; index < document.pages.length; index++) {
        final page = document.pages[index];
        if (index == 0 ||
            index == document.pages.length - 1 ||
            index % 5 == 0) {
          onProgress?.call(
            'Extracting page ${index + 1} of $totalPages.\n$compactFileName\nPlease keep this screen open while the import finishes.',
          );
        }
        final normalizedPageText = _normalizeExtractedText(await page.text);
        pages.add(NotePdfPage(number: page.number, text: normalizedPageText));
      }

      final readablePages = pages
          .where((page) => page.text.trim().isNotEmpty)
          .toList(growable: false);
      onProgress?.call(
        'Finalizing ${readablePages.length} readable pages.\n$compactFileName',
      );
      final normalizedText = readablePages
          .map((page) => page.text)
          .join('\n\n');
      if (normalizedText.isEmpty) {
        throw const NotePdfImportException(
          'This PDF does not contain readable text yet.',
        );
      }

      return NotePdfImportResult(
        fileName: fileName,
        localFilePath: path,
        pageCount: document.length,
        extractedText: normalizedText,
        pages: pages,
      );
    } catch (error) {
      if (error is NotePdfImportException) {
        rethrow;
      }
      throw const NotePdfImportException('Failed to read text from that PDF.');
    }
  }

  String _normalizeExtractedText(String input) {
    final normalizedLines = input
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.trimRight())
        .toList();
    final normalized = normalizedLines.join('\n');
    return normalized
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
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

class NotePdfImportException implements Exception {
  const NotePdfImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

bool isNotePdfImportSupportedPlatform() {
  if (kIsWeb) {
    return false;
  }

  final platform = defaultTargetPlatform;
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}
