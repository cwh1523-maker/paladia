import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/note_pdf_import_service.dart';
import 'package:nexus/features/notes/data/note_pdf_storage_service.dart';

class NoteSlideSourceMaterial {
  const NoteSlideSourceMaterial({
    required this.noteContent,
    required this.pdfSourceText,
    required this.pdfFileName,
    required this.sourceMode,
    required this.wordCount,
  });

  final String noteContent;
  final String? pdfSourceText;
  final String? pdfFileName;
  final String sourceMode;
  final int wordCount;

  bool get hasUsableSource => wordCount > 0;
}

class NoteSlideSourceResolver {
  const NoteSlideSourceResolver({
    NotePdfImportService pdfImportService = const NotePdfImportService(),
    NotePdfStorageService pdfStorageService = const NotePdfStorageService(),
  }) : _pdfImportService = pdfImportService,
       _pdfStorageService = pdfStorageService;

  final NotePdfImportService _pdfImportService;
  final NotePdfStorageService _pdfStorageService;

  Future<NoteSlideSourceMaterial> resolve({
    required NoteModel note,
    NotePdfImportResult? activeImport,
    void Function(String message)? onProgress,
  }) async {
    final noteContent = note.content.trim();
    final pdfSource = note.pdfSource;
    var pdfSourceText = _extractActivePdfText(
      activeImport: activeImport,
      pdfSource: pdfSource,
    );

    if ((pdfSourceText == null || pdfSourceText.isEmpty) && pdfSource != null) {
      final downloadedFile = await _pdfStorageService.downloadSourceToCache(
        pdfSource,
        onProgress: onProgress,
      );
      final cachedImport = await _pdfImportService.readCachedExtraction(
        cacheKey: pdfSource.path,
        localFilePath: downloadedFile.path,
      );
      if (cachedImport != null) {
        pdfSourceText = cachedImport.extractedText.trim();
      } else {
        final rebuiltImport = await _pdfImportService.importFromPath(
          fileName: pdfSource.fileName,
          path: downloadedFile.path,
          onProgress: onProgress,
        );
        await _pdfImportService.writeCachedExtraction(
          cacheKey: pdfSource.path,
          result: rebuiltImport,
        );
        pdfSourceText = rebuiltImport.extractedText.trim();
      }
    }

    final effectivePdfText =
        (pdfSourceText == null || pdfSourceText.trim().isEmpty)
        ? null
        : pdfSourceText.trim();
    final sourceMode = effectivePdfText != null
        ? (noteContent.isEmpty ? 'pdf' : 'pdf_note')
        : 'note';
    final wordCount = _wordCount(
      [?effectivePdfText, if (noteContent.isNotEmpty) noteContent].join(' '),
    );

    return NoteSlideSourceMaterial(
      noteContent: noteContent,
      pdfSourceText: effectivePdfText,
      pdfFileName: pdfSource?.fileName,
      sourceMode: sourceMode,
      wordCount: wordCount,
    );
  }

  String? _extractActivePdfText({
    required NotePdfImportResult? activeImport,
    required NotePdfSourceRef? pdfSource,
  }) {
    if (activeImport == null) {
      return null;
    }
    if (pdfSource != null && activeImport.fileName != pdfSource.fileName) {
      return null;
    }
    final extractedText = activeImport.extractedText.trim();
    return extractedText.isEmpty ? null : extractedText;
  }

  int _wordCount(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }
}
