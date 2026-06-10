import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf_text/pdf_text.dart';

class NotePdfImportResult {
  const NotePdfImportResult({
    required this.fileName,
    required this.pageCount,
    required this.extractedText,
  });

  final String fileName;
  final int pageCount;
  final String extractedText;

  int get wordCount {
    final trimmed = extractedText.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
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

    onProgress?.call('Reading ${file.name}...');
    try {
      final document = await PDFDoc.fromPath(path);
      final extractedText = await document.text;
      final normalizedText = _normalizeExtractedText(extractedText);
      if (normalizedText.isEmpty) {
        throw const NotePdfImportException(
          'This PDF does not contain readable text yet.',
        );
      }

      return NotePdfImportResult(
        fileName: file.name,
        pageCount: document.length,
        extractedText: normalizedText,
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
