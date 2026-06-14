import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/features/ai/data/ai_map_repository.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/generated_map_screen.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/note_pdf_export_service.dart';
import 'package:nexus/features/notes/data/note_pdf_import_service.dart';
import 'package:nexus/features/notes/data/note_pdf_local_cache_paths.dart';
import 'package:nexus/features/notes/data/note_pdf_storage_service.dart';
import 'package:nexus/features/notes/data/note_translation_service.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';

enum _NoteWorkspaceTab { sources, notes, studio }

enum _EditorExitAction { cancel, discard, save }

enum _ImportedPdfAction { sourceOnly, replace, append }

enum _SourceReaderAction { append, replace }

class _SourceReaderResult {
  const _SourceReaderResult({required this.selectedPageIndex, this.action});

  final int selectedPageIndex;
  final _SourceReaderAction? action;
}

class _BusyOverlayCancelled implements Exception {
  const _BusyOverlayCancelled();
}

class _WorkspaceNoticeState {
  const _WorkspaceNoticeState({
    required this.icon,
    required this.iconTint,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color iconTint;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
}

class _DraftPdfSource {
  const _DraftPdfSource({
    required this.fileName,
    this.pageCount,
    this.storageBucket,
    this.storagePath,
    this.pendingUpload = false,
  });

  final String fileName;
  final int? pageCount;
  final String? storageBucket;
  final String? storagePath;
  final bool pendingUpload;

  bool get isStored =>
      storageBucket != null &&
      storageBucket!.trim().isNotEmpty &&
      storagePath != null &&
      storagePath!.trim().isNotEmpty;

  NotePdfSourceRef? get persistedRef {
    if (!isStored) {
      return null;
    }

    return NotePdfSourceRef(
      bucket: storageBucket!.trim(),
      path: storagePath!.trim(),
      fileName: fileName,
      pageCount: pageCount,
    );
  }

  _DraftPdfSource copyWith({
    String? fileName,
    int? pageCount,
    String? storageBucket,
    String? storagePath,
    bool? pendingUpload,
  }) {
    return _DraftPdfSource(
      fileName: fileName ?? this.fileName,
      pageCount: pageCount ?? this.pageCount,
      storageBucket: storageBucket ?? this.storageBucket,
      storagePath: storagePath ?? this.storagePath,
      pendingUpload: pendingUpload ?? this.pendingUpload,
    );
  }
}

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, this.note, this.arrivalMessage});

  final NoteModel? note;
  final String? arrivalMessage;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  static const String _pdfCategoryPrefix = 'PDF: ';
  static const Color darkCanvas = Color(0xFF1A1918);
  static const Color darkPanel = Color(0xFF1F1F22);
  static const Color darkPanelRaised = Color(0xFF26262B);
  static const Color primaryPurple = Color(0xFFC8BCF6);
  static const Color textGrey = Color(0xFFC0BFBD);
  static const Color softGold = Color(0xFFF2D68A);

  final _notesRepository = const NotesRepository();
  final _mapsRepository = const MapsRepository();
  final _aiMapRepository = const AiMapRepository();
  final _translationService = NoteTranslationService();
  final _pdfExportService = const NotePdfExportService();
  final _pdfImportService = const NotePdfImportService();
  final _pdfStorageService = const NotePdfStorageService();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final ValueNotifier<_BusyOverlayState?> _busyOverlayNotifier =
      ValueNotifier<_BusyOverlayState?>(null);

  NoteModel? _currentNote;
  Future<List<MapModel>>? _noteMapsFuture;
  String _savedTitle = '';
  String _savedContent = '';
  String? _savedCategory;
  String? _draftCategory;
  _DraftPdfSource? _savedPdfSource;
  _DraftPdfSource? _draftPdfSource;
  NotePdfImportResult? _activeImportedPdf;
  NotePdfImportResult? _pendingBackgroundImportedPdf;
  String? _autoImportedPdfTitle;
  int? _latestImportedPdfPageCount;
  int _selectedImportedPdfPageIndex = 0;
  int _pdfImportOperationToken = 0;
  int _sourceReaderLoadToken = 0;
  bool _isSaving = false;
  bool _isGeneratingMap = false;
  bool _isDeletingNote = false;
  bool _isTranslating = false;
  bool _isExportingPdf = false;
  bool _isImportingPdf = false;
  bool _isExitPromptOpen = false;
  bool _isReadMode = false;
  bool _isApplyingSystemTitle = false;
  _NoteWorkspaceTab _currentTab = _NoteWorkspaceTab.notes;
  _WorkspaceNoticeState? _workspaceNotice;

  bool get _hasSavedWorkspace => _currentNote != null;
  bool get _hasUnsavedChanges {
    return _titleController.text.trim() != _savedTitle ||
        _contentController.text.trim() != _savedContent ||
        _normalizedCategory(_draftCategory) !=
            _normalizedCategory(_savedCategory) ||
        !_samePdfDraft(_draftPdfSource, _savedPdfSource);
  }

  bool get _isAnyBlockingAction {
    return _isSaving ||
        _isGeneratingMap ||
        _isDeletingNote ||
        _isTranslating ||
        _isExportingPdf ||
        _isImportingPdf ||
        _busyOverlayNotifier.value != null;
  }

  String get _displayTitle {
    final title = _titleController.text.trim();
    return title.isEmpty ? 'Untitled Notebook' : title;
  }

  String? get _activePdfSourceLabel {
    final draftSource = _draftPdfSource;
    if (draftSource != null && draftSource.fileName.trim().isNotEmpty) {
      return draftSource.fileName.trim();
    }

    final category = _normalizedCategory(_draftCategory);
    if (category == null || !category.startsWith(_pdfCategoryPrefix)) {
      return null;
    }
    final sourceLabel = category.substring(_pdfCategoryPrefix.length).trim();
    return sourceLabel.isEmpty ? null : sourceLabel;
  }

  bool get _hasImportedPdfSource => _activePdfSourceLabel != null;

  bool get _hasLoadedImportedPdf => _activeImportedPdf != null;

  bool get _hasPendingBackgroundImport => _pendingBackgroundImportedPdf != null;

  NotePdfPage? get _selectedImportedPdfPage {
    final imported = _activeImportedPdf;
    if (imported == null || imported.pages.isEmpty) {
      return null;
    }
    final clampedIndex = _selectedImportedPdfPageIndex.clamp(
      0,
      imported.pages.length - 1,
    );
    return imported.pages[clampedIndex];
  }

  String get _sourcePreview {
    final selectedPage = _selectedImportedPdfPage;
    if (selectedPage != null && selectedPage.text.trim().isNotEmpty) {
      return selectedPage.text;
    }
    if (_hasPendingBackgroundImport && !_hasImportedPdfSource) {
      return 'A processed PDF is ready in Attached Files. Review it to link the source or move extracted text into Notes.';
    }
    if (_draftPdfSource?.isStored == true) {
      return 'Saved PDF source available. Open the reader to load the stored document back into this workspace.';
    }
    if (_hasImportedPdfSource) {
      return 'PDF source linked. Save the note after import so the reader can reopen it from secure storage later.';
    }
    return _contentPreview;
  }

  int get _wordCount {
    final text = _contentController.text.trim();
    if (text.isEmpty) return 0;
    return text.split(RegExp(r'\s+')).length;
  }

  String get _contentPreview {
    final content = _contentController.text.trim();
    if (content.isEmpty) {
      return 'Write study notes here. This text note is the active source until file uploads are added.';
    }
    return content;
  }

  bool get _isContentEmpty => _contentController.text.trim().isEmpty;

  bool get _hasStoredPdfSource => _draftPdfSource?.isStored == true;

  List<String> _topMetaLabels() {
    switch (_currentTab) {
      case _NoteWorkspaceTab.sources:
        return <String>[
          _hasSavedWorkspace ? 'Saved workspace' : 'Draft workspace',
          _hasImportedPdfSource ? 'PDF source' : 'Text source',
          _hasPendingBackgroundImport && !_hasImportedPdfSource
              ? 'Import ready'
              : _hasImportedPdfSource && _selectedImportedPdfPage != null
              ? 'Page ${_selectedImportedPdfPage!.number}'
              : '$_wordCount words',
        ];
      case _NoteWorkspaceTab.notes:
        return <String>[
          _hasUnsavedChanges
              ? 'Unsaved changes'
              : (_hasSavedWorkspace ? 'Saved' : 'Draft'),
          _hasImportedPdfSource ? 'Refined note' : '$_wordCount words',
          if (_currentNote != null)
            'Updated ${_formatDate(_currentNote!.updatedAt)}',
        ];
      case _NoteWorkspaceTab.studio:
        return <String>[
          _hasSavedWorkspace ? 'Studio linked' : 'Save to unlock Studio',
          _hasSavedWorkspace ? 'Ready for output' : 'Draft only',
        ];
    }
  }

  @override
  void initState() {
    super.initState();
    _currentNote = widget.note;
    _isReadMode = widget.note != null;

    final note = _currentNote;
    if (note != null) {
      _titleController.text = note.title;
      _contentController.text = note.content;
      _savedTitle = note.title.trim();
      _savedContent = note.content.trim();
      _savedCategory = note.category?.trim();
      _draftCategory = _savedCategory;
      _savedPdfSource = _draftPdfSource = _draftPdfSourceFromNote(note);
      final existingPdfSourceLabel = _activePdfSourceLabel;
      if (existingPdfSourceLabel != null &&
          _savedTitle == _titleFromPdfName(existingPdfSourceLabel)) {
        _autoImportedPdfTitle = _savedTitle;
      }
      _noteMapsFuture = _mapsRepository.fetchMapsForNote(note.id);
      unawaited(_hydrateStoredReaderCache());
    }

    _titleController.addListener(_handleTitleChanged);
    _titleController.addListener(_handleDraftChanged);
    _contentController.addListener(_handleDraftChanged);

    final arrivalMessage = widget.arrivalMessage;
    if (arrivalMessage != null && arrivalMessage.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showMessage(arrivalMessage);
      });
    }
  }

  @override
  void dispose() {
    _titleController.removeListener(_handleTitleChanged);
    _titleController.removeListener(_handleDraftChanged);
    _contentController.removeListener(_handleDraftChanged);
    _titleController.dispose();
    _contentController.dispose();
    _busyOverlayNotifier.dispose();
    _translationService.dispose();
    super.dispose();
  }

  void _handleDraftChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _handleTitleChanged() {
    if (_isApplyingSystemTitle) {
      return;
    }

    final autoTitle = _autoImportedPdfTitle;
    if (autoTitle != null && _titleController.text.trim() != autoTitle) {
      _autoImportedPdfTitle = null;
    }
  }

  Future<void> _hydrateStoredReaderCache() async {
    final persistedSource = _draftPdfSource?.persistedRef;
    if (persistedSource == null || _activeImportedPdf != null) {
      return;
    }

    final cachedPdfFile = await NotePdfLocalCachePaths.cachedPdfFile(
      persistedSource.path,
    );
    final cachedImport = await _pdfImportService.readCachedExtraction(
      cacheKey: persistedSource.path,
      localFilePath: cachedPdfFile.path,
    );
    if (!mounted || cachedImport == null) {
      return;
    }

    final currentPersistedSource = _draftPdfSource?.persistedRef;
    if (currentPersistedSource == null ||
        currentPersistedSource.path != persistedSource.path) {
      return;
    }

    _loadImportedPdfIntoWorkspace(cachedImport);
  }

  void _loadImportedPdfIntoWorkspace(NotePdfImportResult imported) {
    final firstReadableIndex = imported.pages.indexWhere(
      (page) => page.text.trim().isNotEmpty,
    );
    final nextSelectedIndex = imported.pages.isEmpty
        ? 0
        : (firstReadableIndex >= 0 ? firstReadableIndex : 0);

    setState(() {
      _activeImportedPdf = imported;
      _latestImportedPdfPageCount = imported.pageCount;
      _selectedImportedPdfPageIndex = nextSelectedIndex;
    });
  }

  Future<_ImportedPdfAction?> _promptImportedPdfAction(
    NotePdfImportResult imported,
  ) {
    return showDialog<_ImportedPdfAction>(
      context: context,
      builder: (dialogContext) {
        return _ActionDialog(
          icon: Icons.picture_as_pdf_outlined,
          accentColor: softGold,
          title: 'Use imported PDF source',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                imported.fileName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${imported.pageCount} pages | ${imported.wordCount} extracted words',
                style: TextStyle(
                  color: textGrey.withValues(alpha: 0.84),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Keep the PDF in Sources only, or move the full extract into Notes now.',
                style: TextStyle(
                  color: textGrey.withValues(alpha: 0.9),
                  fontSize: 13.5,
                  height: 1.5,
                ),
              ),
            ],
          ),
          actions: [
            _DialogButtonSpec(
              label: 'Source Only',
              onPressed: () =>
                  Navigator.pop(dialogContext, _ImportedPdfAction.sourceOnly),
            ),
            _DialogButtonSpec(
              label: 'Replace Notes',
              onPressed: () =>
                  Navigator.pop(dialogContext, _ImportedPdfAction.replace),
            ),
            _DialogButtonSpec(
              label: 'Append to Notes',
              onPressed: () =>
                  Navigator.pop(dialogContext, _ImportedPdfAction.append),
            ),
          ],
        );
      },
    );
  }

  void _showWorkspaceNotice(_WorkspaceNoticeState notice) {
    if (!mounted) return;
    setState(() {
      _workspaceNotice = notice;
    });
  }

  void _dismissWorkspaceNotice() {
    if (!mounted || _workspaceNotice == null) {
      return;
    }
    setState(() {
      _workspaceNotice = null;
    });
  }

  void _showMapGenerationFailureNotice(String message) {
    _showWorkspaceNotice(
      _WorkspaceNoticeState(
        icon: Icons.cloud_off_rounded,
        iconTint: Theme.of(context).colorScheme.error,
        title: 'Map generation paused',
        message: message,
        actionLabel: 'Retry',
        onAction: () {
          _dismissWorkspaceNotice();
          unawaited(_generateNodeMap());
        },
      ),
    );
  }

  Future<void> _reviewPendingBackgroundImport() async {
    final imported = _pendingBackgroundImportedPdf;
    if (imported == null) {
      return;
    }

    _dismissWorkspaceNotice();
    final action = await _promptImportedPdfAction(imported);
    if (!mounted || action == null) {
      return;
    }

    setState(() {
      _pendingBackgroundImportedPdf = null;
    });
    _applyImportedPdfToWorkspace(imported, action: action);
  }

  void _reloadNoteOutputs() {
    final note = _currentNote;
    if (note == null) return;
    setState(() {
      _noteMapsFuture = _mapsRepository.fetchMapsForNote(note.id);
    });
  }

  void _dismissKeyboard() {
    FocusScope.of(context).unfocus();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  bool _samePdfDraft(_DraftPdfSource? left, _DraftPdfSource? right) {
    if (identical(left, right)) {
      return true;
    }
    if (left == null || right == null) {
      return left == right;
    }

    return left.fileName == right.fileName &&
        left.pageCount == right.pageCount &&
        left.storageBucket == right.storageBucket &&
        left.storagePath == right.storagePath &&
        left.pendingUpload == right.pendingUpload;
  }

  _DraftPdfSource? _draftPdfSourceFromNote(NoteModel note) {
    final persistedSource = note.pdfSource;
    if (persistedSource != null) {
      return _DraftPdfSource(
        fileName: persistedSource.fileName,
        pageCount: persistedSource.pageCount,
        storageBucket: persistedSource.bucket,
        storagePath: persistedSource.path,
      );
    }

    final legacySourceLabel = _extractLegacyPdfLabel(note.category);
    if (legacySourceLabel == null) {
      return null;
    }

    return _DraftPdfSource(fileName: legacySourceLabel);
  }

  String? _extractLegacyPdfLabel(String? category) {
    final normalized = _normalizedCategory(category);
    if (normalized == null || !normalized.startsWith(_pdfCategoryPrefix)) {
      return null;
    }

    final sourceLabel = normalized.substring(_pdfCategoryPrefix.length).trim();
    return sourceLabel.isEmpty ? null : sourceLabel;
  }

  String? _normalizedCategory(String? input) {
    final trimmed = input?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  String _titleFromPdfName(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    final rawTitle = dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
    return rawTitle.trim().isEmpty ? 'Imported PDF Note' : rawTitle.trim();
  }

  bool _shouldAutoAdoptPdfTitle(String incomingFileName) {
    final currentTitle = _titleController.text.trim();
    if (currentTitle.isEmpty) {
      return true;
    }

    final currentSourceLabel = _activePdfSourceLabel;
    final currentSourceTitle = currentSourceLabel == null
        ? null
        : _titleFromPdfName(currentSourceLabel);
    final nextPdfTitle = _titleFromPdfName(incomingFileName);

    return currentTitle == nextPdfTitle ||
        currentTitle == _autoImportedPdfTitle ||
        (currentSourceTitle != null && currentTitle == currentSourceTitle);
  }

  void _applySystemTitle(String title) {
    _isApplyingSystemTitle = true;
    _autoImportedPdfTitle = title;
    _titleController.text = title;
    _titleController.selection = TextSelection.collapsed(offset: title.length);
    _isApplyingSystemTitle = false;
  }

  void _syncImportedPdfIntoNote({
    required String text,
    required bool replace,
    required String successMessage,
  }) {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) {
      _showMessage('This source section does not contain readable text yet.');
      return;
    }

    final nextContent = replace
        ? trimmedText
        : [
            _contentController.text.trim(),
            trimmedText,
          ].where((segment) => segment.isNotEmpty).join('\n\n');
    final activeImportedPdf = _activeImportedPdf;
    final shouldAdoptTitle =
        activeImportedPdf != null &&
        _shouldAutoAdoptPdfTitle(activeImportedPdf.fileName);

    setState(() {
      _contentController.text = nextContent;
      _contentController.selection = TextSelection.collapsed(
        offset: _contentController.text.length,
      );
      _currentTab = _NoteWorkspaceTab.notes;
      _isReadMode = false;
    });

    if (shouldAdoptTitle) {
      _applySystemTitle(_titleFromPdfName(activeImportedPdf.fileName));
    }

    _showMessage(successMessage);
  }

  void _applyImportedPdfToWorkspace(
    NotePdfImportResult imported, {
    required _ImportedPdfAction action,
  }) {
    final shouldAdoptTitle = _shouldAutoAdoptPdfTitle(imported.fileName);
    _dismissWorkspaceNotice();

    setState(() {
      _activeImportedPdf = imported;
      _pendingBackgroundImportedPdf = null;
      _draftPdfSource = _DraftPdfSource(
        fileName: imported.fileName,
        pageCount: imported.pageCount,
        pendingUpload: true,
      );
      _selectedImportedPdfPageIndex = imported.pages.indexWhere(
        (page) => page.text.trim().isNotEmpty,
      );
      if (_selectedImportedPdfPageIndex < 0) {
        _selectedImportedPdfPageIndex = 0;
      }
      _draftCategory = '$_pdfCategoryPrefix${imported.fileName}';
      _latestImportedPdfPageCount = imported.pageCount;
      _currentTab = _NoteWorkspaceTab.sources;
    });

    if (shouldAdoptTitle) {
      _applySystemTitle(_titleFromPdfName(imported.fileName));
    }

    switch (action) {
      case _ImportedPdfAction.sourceOnly:
        _showMessage(
          'PDF linked in Sources. Move selected content into Notes when you are ready.',
        );
        break;
      case _ImportedPdfAction.replace:
        _syncImportedPdfIntoNote(
          text: imported.extractedText,
          replace: true,
          successMessage: 'Full PDF extract moved into the note draft.',
        );
        break;
      case _ImportedPdfAction.append:
        _syncImportedPdfIntoNote(
          text: imported.extractedText,
          replace: false,
          successMessage: 'Full PDF extract appended to the note draft.',
        );
        break;
    }
  }

  Future<void> _openSourceReader() async {
    _dismissWorkspaceNotice();
    var imported = _activeImportedPdf;
    if (imported == null || imported.pages.isEmpty) {
      final storedSource = _draftPdfSource;
      if (storedSource?.persistedRef == null) {
        _showMessage(
          'Save the imported PDF source first, or re-import it on this device if this is an older linked note.',
        );
        return;
      }

      final requestToken = ++_sourceReaderLoadToken;
      try {
        final persistedSource = storedSource!.persistedRef!;
        final downloadedImport = await _runWithBusyOverlay<NotePdfImportResult>(
          title: 'Loading Source Reader',
          initialMessage:
              'Downloading the saved PDF source so this workspace can reopen the reader.',
          allowCancel: true,
          cancelLabel: 'Close status',
          onBackgroundCompleteAfterClose: (completedImport) {
            if (!mounted || requestToken != _sourceReaderLoadToken) {
              return;
            }
            final currentPersistedSource = _draftPdfSource?.persistedRef;
            if (currentPersistedSource == null ||
                currentPersistedSource.path != persistedSource.path) {
              return;
            }

            _loadImportedPdfIntoWorkspace(completedImport);
            _showWorkspaceNotice(
              _WorkspaceNoticeState(
                icon: Icons.menu_book_rounded,
                iconTint: softGold,
                title: 'Reader ready',
                message:
                    '${persistedSource.fileName} finished preparing. You can open the extracted reader now.',
                actionLabel: 'Open Reader',
                onAction: () {
                  _dismissWorkspaceNotice();
                  unawaited(_openSourceReader());
                },
              ),
            );
          },
          action: (updateMessage) async {
            final downloadedFile = await _pdfStorageService
                .downloadSourceToCache(
                  persistedSource,
                  onProgress: updateMessage,
                );
            final cachedImport = await _pdfImportService.readCachedExtraction(
              cacheKey: persistedSource.path,
              localFilePath: downloadedFile.path,
            );
            if (cachedImport != null) {
              updateMessage(
                'Using saved local reader data.\n${storedSource.fileName}',
              );
              return cachedImport;
            }
            updateMessage(
              'PDF downloaded.\n${storedSource.fileName}\nRebuilding the reader now.',
            );
            final rebuiltImport = await _pdfImportService.importFromPath(
              fileName: storedSource.fileName,
              path: downloadedFile.path,
              onProgress: updateMessage,
            );
            await _pdfImportService.writeCachedExtraction(
              cacheKey: persistedSource.path,
              result: rebuiltImport,
            );
            return rebuiltImport;
          },
        );
        imported = downloadedImport;
      } on _BusyOverlayCancelled {
        if (!mounted) return;
        _showMessage(
          'Loading status closed. PDF processing may still finish in the background.',
        );
        return;
      } on NotePdfStorageException catch (error) {
        if (!mounted) return;
        _showMessage(error.message);
        return;
      } on NotePdfImportException catch (error) {
        if (!mounted) return;
        _showMessage(error.message);
        return;
      } catch (_) {
        if (!mounted) return;
        _showMessage('Failed to reopen the saved PDF source.');
        return;
      }

      if (!mounted) return;
      final downloadedImport = imported;
      setState(() {
        _activeImportedPdf = downloadedImport;
        _latestImportedPdfPageCount = downloadedImport.pageCount;
      });
    }

    final activeImport = imported;
    if (activeImport.pages.isEmpty) {
      _showMessage('The saved PDF source could not be loaded.');
      return;
    }

    final result = await Navigator.push<_SourceReaderResult>(
      context,
      _buildWorkspaceRoute(
        _SourceReaderScreen(
          sourceLabel: _activePdfSourceLabel ?? 'PDF source',
          pages: activeImport.pages,
          initialPageIndex: _selectedImportedPdfPageIndex,
          readablePageCount: activeImport.nonEmptyPageCount,
        ),
      ),
    );

    if (!mounted || result == null) return;

    final importedAfterReturn = _activeImportedPdf;
    if (importedAfterReturn == null || importedAfterReturn.pages.isEmpty) {
      return;
    }

    final nextIndex = result.selectedPageIndex.clamp(
      0,
      importedAfterReturn.pages.length - 1,
    );

    setState(() {
      _selectedImportedPdfPageIndex = nextIndex;
    });

    final action = result.action;
    if (action == null) {
      return;
    }

    final selectedPage = importedAfterReturn.pages[nextIndex];
    switch (action) {
      case _SourceReaderAction.append:
        _syncImportedPdfIntoNote(
          text: selectedPage.text,
          replace: false,
          successMessage: 'Current source page appended to the note draft.',
        );
        break;
      case _SourceReaderAction.replace:
        _syncImportedPdfIntoNote(
          text: selectedPage.text,
          replace: true,
          successMessage: 'Current source page replaced the note draft.',
        );
        break;
    }
  }

  Future<T> _runWithBusyOverlay<T>({
    required String title,
    required String initialMessage,
    required Future<T> Function(void Function(String message) updateMessage)
    action,
    bool allowCancel = false,
    String cancelLabel = 'Cancel',
    void Function(T value)? onBackgroundCompleteAfterClose,
  }) async {
    final resultCompleter = Completer<T>();
    BuildContext? overlayDialogContext;
    var dismissRequestedBeforeBuild = false;
    var overlayClosed = false;
    var operationActive = true;

    void closeOverlay() {
      if (overlayClosed) {
        return;
      }
      overlayClosed = true;
      _busyOverlayNotifier.value = null;
      if (overlayDialogContext != null) {
        Navigator.of(overlayDialogContext!, rootNavigator: true).pop();
      } else {
        dismissRequestedBeforeBuild = true;
      }
    }

    void cancelOverlay() {
      if (!allowCancel || !operationActive) {
        return;
      }
      operationActive = false;
      if (!resultCompleter.isCompleted) {
        resultCompleter.completeError(const _BusyOverlayCancelled());
      }
      closeOverlay();
    }

    void updateOverlay(String message) {
      if (!operationActive) {
        return;
      }
      _busyOverlayNotifier.value = _BusyOverlayState(
        title: title,
        message: message,
        canCancel: allowCancel,
        cancelLabel: cancelLabel,
        onCancel: allowCancel ? cancelOverlay : null,
      );
    }

    updateOverlay(initialMessage);

    final dialogFuture = showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: title,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        overlayDialogContext = dialogContext;
        if (dismissRequestedBeforeBuild) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!dialogContext.mounted) {
              return;
            }
            Navigator.of(dialogContext, rootNavigator: true).pop();
          });
        }
        return PopScope(
          canPop: false,
          child: ValueListenableBuilder<_BusyOverlayState?>(
            valueListenable: _busyOverlayNotifier,
            builder: (context, state, child) {
              final overlayState =
                  state ??
                  const _BusyOverlayState(
                    title: 'Working...',
                    message: 'Please wait.',
                  );
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: _BusyOverlayCard(state: overlayState),
                ),
              );
            },
          ),
        );
      },
      transitionDuration: const Duration(milliseconds: 140),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    );

    unawaited(() async {
      try {
        final value = await action((message) {
          updateOverlay(message);
        });
        if (operationActive && !resultCompleter.isCompleted) {
          resultCompleter.complete(value);
        } else if (!operationActive) {
          onBackgroundCompleteAfterClose?.call(value);
        }
      } catch (error, stackTrace) {
        if (operationActive && !resultCompleter.isCompleted) {
          resultCompleter.completeError(error, stackTrace);
        }
      } finally {
        closeOverlay();
      }
    }());

    try {
      return await resultCompleter.future;
    } finally {
      await dialogFuture.catchError((_) {});
    }
  }

  Route<T> _buildWorkspaceRoute<T>(Widget child) {
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => child,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.02),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _openGeneratedMap(MapModel map) async {
    await Navigator.push(
      context,
      _buildWorkspaceRoute(GeneratedMapScreen(map: map)),
    );
    if (!mounted) return;
    _reloadNoteOutputs();
  }

  Future<bool> _saveNote({bool showFeedback = true}) async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty) {
      _showMessage('Title is required.');
      return false;
    }

    setState(() {
      _isSaving = true;
    });

    NotePdfSourceRef? uploadedPdfSource;
    final previousPdfSource = _savedPdfSource?.persistedRef;
    NotePdfImportResult? importedPdfForCache;

    try {
      var pdfSourceForSave = _draftPdfSource?.persistedRef;
      if (_draftPdfSource?.pendingUpload == true) {
        final imported = _activeImportedPdf;
        if (imported == null || imported.localFilePath.trim().isEmpty) {
          _showMessage(
            'Re-import the PDF source before saving so it can be stored for the reader.',
          );
          return false;
        }

        final localPdfFile = File(imported.localFilePath);
        importedPdfForCache = imported;
        if (!await localPdfFile.exists()) {
          _showMessage(
            'The selected PDF is no longer available on this device. Re-import it before saving.',
          );
          return false;
        }

        uploadedPdfSource = await _runWithBusyOverlay<NotePdfSourceRef>(
          title: 'Saving PDF Source',
          initialMessage:
              'Uploading the PDF source to secure storage so this workspace can reopen it later.',
          action: (updateMessage) {
            return _pdfStorageService.uploadSource(
              file: localPdfFile,
              fileName: imported.fileName,
              pageCount: imported.pageCount,
              noteId: _currentNote?.id,
              onProgress: updateMessage,
            );
          },
        );
        pdfSourceForSave = uploadedPdfSource;
      }

      final savedNote = _hasSavedWorkspace
          ? await _notesRepository.updateNote(
              id: _currentNote!.id,
              title: title,
              content: content,
              category: _normalizedCategory(_draftCategory),
              pdfSource: pdfSourceForSave,
            )
          : await _notesRepository.createNote(
              title: title,
              content: content,
              category: _normalizedCategory(_draftCategory),
              pdfSource: pdfSourceForSave,
            );

      if (!mounted) return false;

      if (previousPdfSource != null &&
          uploadedPdfSource != null &&
          (previousPdfSource.bucket != uploadedPdfSource.bucket ||
              previousPdfSource.path != uploadedPdfSource.path)) {
        try {
          await _pdfStorageService.deleteStoredSource(
            bucket: previousPdfSource.bucket,
            path: previousPdfSource.path,
          );
          await _pdfImportService.clearCachedExtraction(
            cacheKey: previousPdfSource.path,
          );
        } catch (_) {
          // Keep the note save successful even if old-source cleanup fails.
        }
      }

      setState(() {
        _currentNote = savedNote;
        _savedTitle = savedNote.title.trim();
        _savedContent = savedNote.content.trim();
        _savedCategory = savedNote.category?.trim();
        _draftCategory = _savedCategory;
        _savedPdfSource = _draftPdfSourceFromNote(savedNote);
        _draftPdfSource = _savedPdfSource;
        _latestImportedPdfPageCount = _savedPdfSource?.pageCount;
        _noteMapsFuture = _mapsRepository.fetchMapsForNote(savedNote.id);
      });

      if (uploadedPdfSource != null && importedPdfForCache != null) {
        final importedSourceFile = File(importedPdfForCache.localFilePath);
        if (await importedSourceFile.exists()) {
          await NotePdfLocalCachePaths.storePdfCopy(
            cacheKey: uploadedPdfSource.path,
            sourceFile: importedSourceFile,
          );
        }
        await _pdfImportService.writeCachedExtraction(
          cacheKey: uploadedPdfSource.path,
          result: importedPdfForCache,
        );
      }

      if (showFeedback) {
        _showMessage('Note saved.');
      }
      return true;
    } catch (_) {
      if (uploadedPdfSource != null) {
        try {
          await _pdfStorageService.deleteStoredSource(
            bucket: uploadedPdfSource.bucket,
            path: uploadedPdfSource.path,
          );
        } catch (_) {
          // Preserve the original save failure for the caller path.
        }
      }
      if (!mounted) return false;
      _showMessage('Failed to save note.');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _generateNodeMap() async {
    if (_isGeneratingMap) {
      _showMessage('Map generation already in progress.');
      return;
    }

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      _showMessage('Add a note title before generating a node map.');
      return;
    }
    if (_contentController.text.trim().isEmpty) {
      _showMessage('Add note content before generating a node map.');
      return;
    }

    final saved = await _saveNote(showFeedback: false);
    if (!saved) return;

    final note = _currentNote;
    if (note == null) return;

    setState(() {
      _isGeneratingMap = true;
    });

    try {
      final generated = await _aiMapRepository.generateMapFromNote(note);
      final createdMap = await _mapsRepository.createGeneratedMapFromNote(
        noteId: note.id,
        title: generated.mapTitle,
        nodes: generated.nodes,
        edges: generated.edges,
      );
      if (!mounted) return;
      _dismissWorkspaceNotice();
      _reloadNoteOutputs();
      _showMessage('Node map generated for this workspace.');
      setState(() {
        _currentTab = _NoteWorkspaceTab.studio;
      });
      await _openGeneratedMap(createdMap);
    } on AppException catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
      _showMapGenerationFailureNotice(error.message);
    } catch (_) {
      if (!mounted) return;
      const message = 'Failed to generate AI map.';
      _showMessage(message);
      _showMapGenerationFailureNotice(message);
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingMap = false;
        });
      }
    }
  }

  void _switchTab(_NoteWorkspaceTab tab) {
    if (_currentTab == tab) return;
    _dismissKeyboard();
    setState(() {
      _currentTab = tab;
    });
  }

  void _setReadMode(bool value) {
    _dismissKeyboard();
    setState(() {
      _isReadMode = value;
    });
  }

  Future<void> _showNoteActions() async {
    _dismissKeyboard();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        Future<void> runAction(Future<void> Function() action) async {
          Navigator.pop(sheetContext);
          await action();
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
          child: Container(
            decoration: BoxDecoration(
              color: darkPanelRaised,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white10),
            ),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 18),
                      _buildSectionLabel('Note'),
                      if (_hasUnsavedChanges)
                        _SheetActionTile(
                          icon: Icons.save_outlined,
                          title: _hasSavedWorkspace
                              ? 'Save changes'
                              : 'Create workspace',
                          onTap: _isSaving
                              ? null
                              : () => runAction(_saveFromMenu),
                        ),
                      _SheetActionTile(
                        icon: Icons.edit_outlined,
                        title: 'Rename',
                        onTap: () => runAction(_showRenameDialog),
                      ),
                      _SheetActionTile(
                        icon: _isReadMode
                            ? Icons.edit_note_rounded
                            : Icons.visibility_outlined,
                        title: _isReadMode
                            ? 'Switch to edit mode'
                            : 'Switch to read mode',
                        onTap: () async {
                          Navigator.pop(sheetContext);
                          _setReadMode(!_isReadMode);
                        },
                      ),
                      _SheetActionTile(
                        icon: Icons.copy_all_outlined,
                        title: 'Duplicate',
                        onTap: () => runAction(_duplicateNote),
                      ),
                      const SizedBox(height: 8),
                      _buildSectionLabel('Outputs'),
                      _SheetActionTile(
                        icon: Icons.translate_rounded,
                        title: 'Translate',
                        onTap: _isTranslating
                            ? null
                            : () => runAction(_showTranslateSheet),
                      ),
                      _SheetActionTile(
                        icon: Icons.picture_as_pdf_outlined,
                        title: 'Export as PDF',
                        onTap: _isExportingPdf
                            ? null
                            : () => runAction(_exportCurrentNoteAsPdf),
                      ),
                      const SizedBox(height: 8),
                      _buildSectionLabel('Danger Zone'),
                      _SheetActionTile(
                        icon: Icons.delete_outline_rounded,
                        iconColor: const Color(0xFFFF8A8A),
                        title: _hasSavedWorkspace
                            ? 'Delete note'
                            : 'Discard draft',
                        subtitle: _hasSavedWorkspace
                            ? 'Remove the note and its generated maps.'
                            : 'Drop unsaved text.',
                        onTap: _isDeletingNote
                            ? null
                            : () => runAction(_confirmDeleteNote),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _saveFromMenu() async {
    await _saveNote();
  }

  Future<void> _showRenameDialog() async {
    final controller = TextEditingController(text: _displayTitle);

    final nextTitle = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return _ActionDialog(
          icon: Icons.edit_outlined,
          accentColor: primaryPurple,
          title: 'Rename note',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Title',
                style: TextStyle(
                  color: textGrey,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                autofocus: true,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Notebook title',
                  hintStyle: TextStyle(
                    color: textGrey.withValues(alpha: 0.45),
                    fontWeight: FontWeight.w500,
                  ),
                  filled: true,
                  fillColor: darkCanvas,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: primaryPurple.withValues(alpha: 0.18),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: primaryPurple),
                  ),
                ),
                onSubmitted: (value) =>
                    Navigator.pop(dialogContext, value.trim()),
              ),
            ],
          ),
          actions: [
            _DialogButtonSpec(
              label: 'Cancel',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            _DialogButtonSpec(
              label: 'Rename',
              isPrimary: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
            ),
          ],
        );
      },
    );

    if (!mounted || nextTitle == null) return;
    if (nextTitle.isEmpty) {
      _showMessage('Title is required.');
      return;
    }

    _titleController.text = nextTitle;
    _titleController.selection = TextSelection.collapsed(
      offset: nextTitle.length,
    );
    _autoImportedPdfTitle = null;

    if (_hasSavedWorkspace) {
      await _saveNote(showFeedback: false);
      if (!mounted) return;
      _showMessage('Note renamed.');
    }
  }

  Future<void> _duplicateNote() async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty && content.isEmpty) {
      _showMessage('Add some note content before duplicating it.');
      return;
    }

    try {
      final duplicate = await _notesRepository.createNote(
        title: title.isEmpty ? 'Untitled Notebook Copy' : '$title Copy',
        content: content,
        category: _normalizedCategory(_draftCategory),
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        _buildWorkspaceRoute(
          NoteEditorScreen(note: duplicate, arrivalMessage: 'Copy created.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to duplicate note.');
    }
  }

  Future<void> _attemptCloseEditor() async {
    if (!mounted) return;

    if (_isAnyBlockingAction) {
      _showMessage('Wait for the current action to finish first.');
      return;
    }

    if (!_hasUnsavedChanges) {
      Navigator.pop(context);
      return;
    }

    if (_isExitPromptOpen) {
      return;
    }

    _isExitPromptOpen = true;
    final action = await showDialog<_EditorExitAction>(
      context: context,
      builder: (dialogContext) {
        return _ActionDialog(
          icon: Icons.exit_to_app_rounded,
          accentColor: softGold,
          title: 'Leave this note?',
          content: Text(
            'You have unsaved changes in this workspace. Save before leaving, or discard the draft changes.',
            style: TextStyle(
              color: textGrey.withValues(alpha: 0.88),
              fontSize: 14,
              height: 1.45,
            ),
          ),
          actions: [
            _DialogButtonSpec(
              label: 'Cancel',
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.cancel),
            ),
            _DialogButtonSpec(
              label: 'Discard',
              isDestructive: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.discard),
            ),
            _DialogButtonSpec(
              label: 'Save',
              isPrimary: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.save),
            ),
          ],
        );
      },
    );
    _isExitPromptOpen = false;

    if (!mounted || action == null || action == _EditorExitAction.cancel) {
      return;
    }

    if (action == _EditorExitAction.discard) {
      Navigator.pop(context);
      return;
    }

    final saved = await _saveNote(showFeedback: false);
    if (!mounted || !saved) return;
    Navigator.pop(context);
  }

  Future<void> _importPdfSource() async {
    if (!isNotePdfImportSupportedPlatform()) {
      _showMessage('PDF import currently works on Android and iOS only.');
      return;
    }

    if (_isImportingPdf) {
      _showMessage('PDF import is already in progress.');
      return;
    }

    setState(() {
      _isImportingPdf = true;
    });

    NotePdfFileSelection? selectedPdf;
    late final NotePdfImportResult imported;
    final requestToken = ++_pdfImportOperationToken;
    try {
      selectedPdf = await _pdfImportService.pickPdfFile();
      if (selectedPdf == null) {
        return;
      }

      imported = await _runWithBusyOverlay<NotePdfImportResult>(
        title: 'Importing PDF',
        initialMessage:
            'Preparing the selected PDF for this workspace. Larger PDFs can take a little longer on mobile.',
        allowCancel: true,
        cancelLabel: 'Close status',
        onBackgroundCompleteAfterClose: (completedImport) {
          if (!mounted || requestToken != _pdfImportOperationToken) {
            return;
          }
          setState(() {
            _pendingBackgroundImportedPdf = completedImport;
          });
          _showWorkspaceNotice(
            _WorkspaceNoticeState(
              icon: Icons.picture_as_pdf_outlined,
              iconTint: softGold,
              title: 'Import ready',
              message:
                  '${completedImport.fileName} finished processing. Review it now to choose how it enters this workspace.',
              actionLabel: 'Review import',
              onAction: () {
                unawaited(_reviewPendingBackgroundImport());
              },
            ),
          );
        },
        action: (updateMessage) async {
          return _pdfImportService.importFromPath(
            fileName: selectedPdf!.fileName,
            path: selectedPdf.path,
            onProgress: updateMessage,
          );
        },
      );
    } on _BusyOverlayCancelled {
      if (!mounted) return;
      _showMessage(
        'Import status closed. PDF processing may still finish in the background.',
      );
      return;
    } on NotePdfImportException catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
      return;
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to import the PDF source.');
      return;
    } finally {
      if (mounted) {
        setState(() {
          _isImportingPdf = false;
        });
      }
    }

    if (!mounted) return;

    final action = await _promptImportedPdfAction(imported);

    if (!mounted || action == null) return;

    _applyImportedPdfToWorkspace(imported, action: action);
  }

  Future<void> _confirmDeleteNote() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return _ActionDialog(
          icon: Icons.delete_outline_rounded,
          accentColor: const Color(0xFFFF8A8A),
          title: _hasSavedWorkspace ? 'Delete note?' : 'Discard draft?',
          content: Text(
            _hasSavedWorkspace
                ? 'This removes the note from My Notes and deletes generated maps created from it.'
                : 'This closes the draft and removes its unsaved text.',
            style: TextStyle(
              color: textGrey.withValues(alpha: 0.88),
              fontSize: 14,
              height: 1.45,
            ),
          ),
          actions: [
            _DialogButtonSpec(
              label: 'Cancel',
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            _DialogButtonSpec(
              label: _hasSavedWorkspace ? 'Delete' : 'Discard',
              isDestructive: true,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    if (!_hasSavedWorkspace) {
      Navigator.pop(context);
      return;
    }

    final noteId = _currentNote!.id;
    final persistedPdfSource = _savedPdfSource?.persistedRef;
    setState(() {
      _isDeletingNote = true;
    });

    try {
      await _notesRepository.deleteNote(noteId);
      if (persistedPdfSource != null) {
        await _pdfImportService.clearCachedExtraction(
          cacheKey: persistedPdfSource.path,
        );
      }
      if (!mounted) return;
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to delete note.');
    } finally {
      if (mounted) {
        setState(() {
          _isDeletingNote = false;
        });
      }
    }
  }

  Future<void> _exportCurrentNoteAsPdf() async {
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty && content.isEmpty) {
      _showMessage('Add some note content before exporting.');
      return;
    }

    setState(() {
      _isExportingPdf = true;
    });

    try {
      await _runWithBusyOverlay<void>(
        title: 'Preparing PDF',
        initialMessage: 'Gathering the note content for export...',
        action: (updateMessage) async {
          await _pdfExportService.exportNote(
            title: title,
            content: content,
            onProgress: updateMessage,
          );
        },
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to export note as PDF.');
    } finally {
      if (mounted) {
        setState(() {
          _isExportingPdf = false;
        });
      }
    }
  }

  Future<void> _showTranslateSheet() async {
    if (!isNoteTranslationSupportedPlatform()) {
      _showMessage('Translate currently works on Android and iOS only.');
      return;
    }

    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    if (title.isEmpty && content.isEmpty) {
      _showMessage('Add some note content before translating.');
      return;
    }

    setState(() {
      _isTranslating = true;
    });

    late final NoteLanguageDetection detection;
    try {
      detection = await _translationService.detectLanguage(
        <String>[
          if (title.isNotEmpty) title,
          if (content.isNotEmpty) content,
        ].join('\n\n'),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isTranslating = false;
      });
      _showMessage('Language detection failed.');
      return;
    }

    if (!mounted) return;

    setState(() {
      _isTranslating = false;
    });

    final selectedTarget = await showModalBottomSheet<NoteTranslationOption>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        var localSelection = NoteTranslationService.supportedTargets.first;

        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
              child: Container(
                decoration: BoxDecoration(
                  color: darkPanelRaised,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.white10),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Translate',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Current language: ${detection.label}${detection.isSupported ? '' : ' (unsupported)'}',
                          style: TextStyle(
                            color: textGrey.withValues(alpha: 0.82),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: Colors.white10),
                          ),
                          child: Text(
                            'Creates a new copy. Your current note stays unchanged.',
                            style: TextStyle(
                              color: textGrey.withValues(alpha: 0.9),
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Chinese and English variants are best-effort.',
                          style: TextStyle(
                            color: textGrey.withValues(alpha: 0.72),
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...NoteTranslationService.supportedTargets.map(
                          (option) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: detection.isSupported
                                    ? () {
                                        setModalState(() {
                                          localSelection = option;
                                        });
                                      }
                                    : null,
                                child: Ink(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: localSelection == option
                                        ? primaryPurple.withValues(alpha: 0.12)
                                        : Colors.black.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: localSelection == option
                                          ? primaryPurple.withValues(
                                              alpha: 0.32,
                                            )
                                          : Colors.white10,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          option.label,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        localSelection == option
                                            ? Icons.check_circle_rounded
                                            : Icons.circle_outlined,
                                        color: localSelection == option
                                            ? primaryPurple
                                            : textGrey,
                                        size: 20,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: detection.isSupported
                                ? () => Navigator.pop(
                                    sheetContext,
                                    localSelection,
                                  )
                                : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: primaryPurple,
                              foregroundColor: darkCanvas,
                              minimumSize: const Size.fromHeight(50),
                            ),
                            child: const Text(
                              'Create translated copy',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (!mounted || selectedTarget == null) return;

    setState(() {
      _isTranslating = true;
    });

    try {
      final translatedNote = await _runWithBusyOverlay<NoteModel>(
        title: 'Creating Translation',
        initialMessage: 'Preparing the note for translation...',
        action: (updateMessage) async {
          final result = await _translationService.translateNote(
            title: title,
            content: content,
            target: selectedTarget,
            onProgress: updateMessage,
          );

          final translatedTitle = result.translatedTitle.trim().isEmpty
              ? '$_displayTitle (${result.option.label})'
              : result.translatedTitle.trim();

          updateMessage('Saving the translated copy...');
          final createdNote = await _notesRepository.createNote(
            title: translatedTitle,
            content: result.translatedContent,
            category: _normalizedCategory(_draftCategory),
          );
          return createdNote;
        },
      );

      if (!mounted) return;

      await Navigator.push(
        context,
        _buildWorkspaceRoute(
          NoteEditorScreen(
            note: translatedNote,
            arrivalMessage: 'Translated copy ready in ${selectedTarget.label}.',
          ),
        ),
      );
    } on NoteTranslationException catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
    } catch (_) {
      if (!mounted) return;
      _showMessage('Failed to translate note.');
    } finally {
      if (mounted) {
        setState(() {
          _isTranslating = false;
        });
      }
    }
  }

  String _formatDate(DateTime input) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final date = input.toLocal();
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  Widget _buildBody() {
    switch (_currentTab) {
      case _NoteWorkspaceTab.sources:
        return _buildSourcesTab();
      case _NoteWorkspaceTab.notes:
        return _buildNotesTab();
      case _NoteWorkspaceTab.studio:
        return _buildStudioTab();
    }
  }

  Widget _buildReadableNoteContent() {
    if (_isContentEmpty) {
      return Text(
        'This note is empty.',
        style: TextStyle(
          color: textGrey.withValues(alpha: 0.72),
          fontSize: 16,
          height: 1.7,
        ),
      );
    }

    final paragraphs = _contentController.text
        .trim()
        .split(RegExp(r'\n\s*\n'))
        .where((part) => part.trim().isNotEmpty)
        .toList();

    final blocks = paragraphs.isEmpty
        ? <String>[_contentController.text.trim()]
        : paragraphs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks
          .map(
            (paragraph) => Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: SelectableText(
                paragraph.trim(),
                style: const TextStyle(
                  color: textGrey,
                  fontSize: 16.5,
                  height: 1.8,
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildSourcesTab() {
    final pendingBackgroundImport = _pendingBackgroundImportedPdf;
    final hasPendingBackgroundImport = pendingBackgroundImport != null;

    return SingleChildScrollView(
      key: const ValueKey<String>('sources'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionLabel('Active Source'),
          _InfoCard(
            icon: _hasImportedPdfSource
                ? Icons.picture_as_pdf_outlined
                : Icons.description_outlined,
            iconTint: _hasImportedPdfSource ? softGold : primaryPurple,
            title: _hasImportedPdfSource
                ? _activePdfSourceLabel!
                : _displayTitle,
            subtitle: _hasImportedPdfSource
                ? 'This imported PDF currently feeds the note draft that Studio will use after the next save.'
                : 'Your written note is the live study source for Studio generation today.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MetaChip(
                      label: _hasSavedWorkspace
                          ? 'Saved workspace'
                          : 'Draft workspace',
                    ),
                    _MetaChip(
                      label: _hasImportedPdfSource ? 'PDF source' : 'Text note',
                    ),
                    if (_latestImportedPdfPageCount != null)
                      _MetaChip(label: '${_latestImportedPdfPageCount!} pages'),
                    _MetaChip(label: '$_wordCount words'),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  _sourcePreview,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _buildSectionLabel('Attached Files'),
          _InfoCard(
            icon: hasPendingBackgroundImport
                ? Icons.download_done_rounded
                : _hasImportedPdfSource
                ? Icons.picture_as_pdf_outlined
                : Icons.upload_file_outlined,
            iconTint: softGold,
            title: hasPendingBackgroundImport
                ? 'Background import ready'
                : (_hasImportedPdfSource ? 'Imported PDF ready' : 'Import PDF'),
            subtitle: hasPendingBackgroundImport
                ? 'This PDF finished processing after you closed the status window. Review it now to choose how it enters this workspace.'
                : (_hasImportedPdfSource
                      ? 'Review the extracted text in Notes, then save so the PDF source stays reopenable from storage.'
                      : 'Bring a study PDF into this workspace, then refine the extracted text before generating a map.'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Text(
                    hasPendingBackgroundImport
                        ? '${pendingBackgroundImport.fileName} is ready to review. Your current source stays unchanged until you choose whether to keep it in Sources only, replace Notes, or append into Notes.'
                        : (_hasImportedPdfSource
                              ? 'Current source: ${_activePdfSourceLabel!}. Keep the PDF here as source material, then move only the pages or chunks you want into Notes.'
                              : 'Pick a PDF to link it into this workspace. Notes stays editable, so imported source text does not have to become one giant note body.'),
                    style: const TextStyle(
                      color: textGrey,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
                if (hasPendingBackgroundImport) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _MetaChip(
                        label: '${pendingBackgroundImport.pageCount} pages',
                      ),
                      _MetaChip(
                        label:
                            '${pendingBackgroundImport.nonEmptyPageCount} readable pages',
                      ),
                      _MetaChip(
                        label:
                            '${pendingBackgroundImport.wordCount} extracted words',
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      onPressed: hasPendingBackgroundImport
                          ? _reviewPendingBackgroundImport
                          : (_isImportingPdf ? null : _importPdfSource),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryPurple,
                        foregroundColor: darkCanvas,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: _isImportingPdf
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: darkCanvas,
                              ),
                            )
                          : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: Text(
                        hasPendingBackgroundImport
                            ? 'Review import'
                            : _isImportingPdf
                            ? 'Importing PDF...'
                            : (_hasImportedPdfSource
                                  ? 'Import another PDF'
                                  : 'Import PDF'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (hasPendingBackgroundImport)
                      OutlinedButton(
                        onPressed: _isImportingPdf ? null : _importPdfSource,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Import another PDF',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      )
                    else if (_hasImportedPdfSource)
                      OutlinedButton(
                        onPressed: () => _switchTab(_NoteWorkspaceTab.notes),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: const Text(
                          'Review in Notes',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (_hasImportedPdfSource) ...[
            const SizedBox(height: 18),
            _buildSectionLabel('Read Source'),
            if (_hasLoadedImportedPdf && _selectedImportedPdfPage != null)
              _InfoCard(
                icon: Icons.menu_book_rounded,
                iconTint: softGold,
                title: 'Open source reader',
                subtitle:
                    'Use the dedicated full-screen reader to inspect source pages, then move only the useful parts into Notes.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _MetaChip(
                          label: 'Page ${_selectedImportedPdfPage!.number}',
                        ),
                        _MetaChip(
                          label:
                              '${_activeImportedPdf!.nonEmptyPageCount} readable pages',
                        ),
                        _MetaChip(
                          label:
                              '${_selectedImportedPdfPage!.wordCount} page words',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _selectedImportedPdfPage!.text.trim().isEmpty
                          ? 'This page does not contain readable extracted text yet, but you can still move across the full source in the reader.'
                          : _selectedImportedPdfPage!.text,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ElevatedButton.icon(
                          onPressed: _openSourceReader,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryPurple,
                            foregroundColor: darkCanvas,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(
                            Icons.open_in_full_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Open Reader',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => _switchTab(_NoteWorkspaceTab.notes),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white12),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: const Text(
                            'Open Notes',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            else
              _InfoCard(
                icon: Icons.picture_as_pdf_outlined,
                iconTint: softGold,
                title: _hasStoredPdfSource
                    ? 'Saved PDF source'
                    : 'PDF source linked',
                subtitle: _hasStoredPdfSource
                    ? 'This source is stored in the backend now. Open the reader to download it back into this workspace when needed.'
                    : 'This source label exists from the older flow. Re-import and save once if you want the reader to reopen it from storage later.',
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    TextButton(
                      onPressed: _hasStoredPdfSource ? _openSourceReader : null,
                      child: const Text('Open Reader'),
                    ),
                    TextButton(
                      onPressed: _isImportingPdf ? null : _importPdfSource,
                      child: Text(
                        _hasStoredPdfSource ? 'Replace PDF' : 'Re-import PDF',
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 18),
          _buildSectionLabel('Workspace Flow'),
          _InfoCard(
            icon: Icons.route_outlined,
            iconTint: Colors.white,
            title: 'Keep the flow simple',
            subtitle:
                'Source first, then note clarity, then Studio output. This keeps future file support from becoming messy.',
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _FlowLine(
                  title: 'Sources',
                  detail: 'Raw material the user studies from',
                ),
                SizedBox(height: 10),
                _FlowLine(
                  title: 'Notes',
                  detail: 'The user writes, edits, and sharpens understanding',
                ),
                SizedBox(height: 10),
                _FlowLine(
                  title: 'Studio',
                  detail:
                      'Generate outputs like node maps from the chosen source',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesTab() {
    return Padding(
      key: const ValueKey<String>('notes'),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: BoxDecoration(
                color: darkPanel,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 10,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: _ModeToggle(
                      isReadMode: _isReadMode,
                      onReadTap: () => _setReadMode(true),
                      onEditTap: () => _setReadMode(false),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_hasImportedPdfSource) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      decoration: BoxDecoration(
                        color: softGold.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: softGold.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.picture_as_pdf_outlined,
                            color: softGold,
                            size: 15,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _isContentEmpty
                                  ? 'This note is still empty. Read the source in Sources, then move in only the pages or excerpts you want to refine here.'
                                  : 'This note is the refined study layer. Keep the full PDF in Sources, and use Notes for the parts you actually want to sharpen.',
                              style: TextStyle(
                                color: textGrey.withValues(alpha: 0.9),
                                fontSize: 11.5,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (_isReadMode) ...[
                    Text(
                      _displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: _hasImportedPdfSource ? 19 : 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: double.infinity,
                      height: 1,
                      color: Colors.white10,
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Scrollbar(
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(right: 6),
                          child: _buildReadableNoteContent(),
                        ),
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: _titleController,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Untitled notebook',
                        hintStyle: TextStyle(
                          color: Colors.white38,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        isCollapsed: true,
                        contentPadding: EdgeInsets.zero,
                        filled: false,
                      ),
                      onTapOutside: (_) => _dismissKeyboard(),
                    ),
                    const SizedBox(height: 6),
                    if (_isContentEmpty) ...[
                      Text(
                        _hasImportedPdfSource
                            ? 'Start writing here, or pull in selected source pages from Sources.'
                            : 'Start writing here.',
                        style: TextStyle(
                          color: textGrey.withValues(alpha: 0.74),
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Expanded(
                      child: TextField(
                        controller: _contentController,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        style: const TextStyle(
                          color: textGrey,
                          fontSize: 15.5,
                          height: 1.62,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Write your note...',
                          hintStyle: TextStyle(
                            color: Colors.white24,
                            fontSize: 15.5,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: EdgeInsets.zero,
                          filled: false,
                        ),
                        onTapOutside: (_) => _dismissKeyboard(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _hasSavedWorkspace
                ? (_currentNote == null
                      ? 'Studio uses the latest saved note.'
                      : 'Updated ${_formatDate(_currentNote!.updatedAt)}. Studio uses the latest saved note.')
                : 'Save once to unlock Studio.',
            style: TextStyle(
              color: textGrey.withValues(alpha: 0.7),
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudioTab() {
    return FutureBuilder<List<MapModel>>(
      key: const ValueKey<String>('studio'),
      future: _noteMapsFuture,
      builder: (context, snapshot) {
        final savedMaps = snapshot.data ?? const <MapModel>[];
        final latestMap = savedMaps.isEmpty ? null : savedMaps.first;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_hasImportedPdfSource) ...[
                _buildSectionLabel('Active Source'),
                _InfoCard(
                  icon: Icons.picture_as_pdf_outlined,
                  iconTint: softGold,
                  title: _activePdfSourceLabel!,
                  subtitle:
                      'Studio generation will use the latest saved note text derived from this imported PDF source.',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      const _MetaChip(label: 'PDF source'),
                      if (_latestImportedPdfPageCount != null)
                        _MetaChip(
                          label: '${_latestImportedPdfPageCount!} pages',
                        ),
                      _MetaChip(
                        label: _hasUnsavedChanges
                            ? 'Save before generate'
                            : 'Ready for generate',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
              ],
              if (_hasImportedPdfSource && _isContentEmpty) ...[
                _InfoCard(
                  icon: Icons.edit_note_rounded,
                  iconTint: softGold,
                  title: 'Studio waits for refined note content',
                  subtitle:
                      'A linked PDF source is not enough on its own. Move selected pages or excerpts into Notes first, then save before generating.',
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => _switchTab(_NoteWorkspaceTab.sources),
                      child: const Text('Open Sources'),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
              ],
              _buildSectionLabel('Generate'),
              _StudioActionCard(
                icon: Icons.account_tree_rounded,
                iconTint: primaryPurple,
                title: 'Node Map',
                subtitle:
                    'Turn the saved note into a visual map after you refine the source material in Notes.',
                statusLabel: !_hasSavedWorkspace
                    ? 'Save note first'
                    : _isContentEmpty
                    ? 'Add note content first'
                    : (latestMap == null
                          ? 'Ready to generate'
                          : 'Ready to regenerate'),
                primaryActionLabel: latestMap == null
                    ? 'Generate'
                    : 'Regenerate',
                onPrimaryAction:
                    !_hasSavedWorkspace || _isGeneratingMap || _isContentEmpty
                    ? null
                    : _generateNodeMap,
                secondaryActionLabel: latestMap == null ? null : 'Open latest',
                onSecondaryAction: latestMap == null
                    ? null
                    : () => _openGeneratedMap(latestMap),
                isBusy: _isGeneratingMap,
              ),
              const SizedBox(height: 14),
              const _StudioActionCard(
                icon: Icons.quiz_outlined,
                iconTint: softGold,
                title: 'Quiz',
                subtitle:
                    'Generate a guided question set from the same source once this workflow batch is stable.',
                statusLabel: 'Planned output',
              ),
              const SizedBox(height: 14),
              const _StudioActionCard(
                icon: Icons.style_outlined,
                iconTint: Colors.white,
                title: 'Flashcards',
                subtitle:
                    'Create compact revision cards later without changing the source or note structure.',
                statusLabel: 'Planned output',
              ),
              const SizedBox(height: 22),
              _buildSectionLabel('Saved Outputs'),
              if (!_hasSavedWorkspace)
                _InfoCard(
                  icon: Icons.lock_outline_rounded,
                  iconTint: Colors.white,
                  title: 'Studio unlocks after first save',
                  subtitle:
                      'Save the note once so outputs can stay linked to a stable workspace record.',
                  child: const SizedBox.shrink(),
                )
              else if (snapshot.connectionState == ConnectionState.waiting)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: darkPanel,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: const Column(
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: primaryPurple,
                        ),
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Loading saved outputs...',
                        style: TextStyle(color: textGrey, fontSize: 13),
                      ),
                    ],
                  ),
                )
              else if (snapshot.hasError)
                _InfoCard(
                  icon: Icons.error_outline_rounded,
                  iconTint: Colors.redAccent,
                  title: 'Failed to load outputs',
                  subtitle:
                      'The note is still intact. Refresh this screen or save again after connectivity stabilizes.',
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _reloadNoteOutputs,
                      child: const Text('Retry'),
                    ),
                  ),
                )
              else if (savedMaps.isEmpty)
                _InfoCard(
                  icon: Icons.layers_clear_outlined,
                  iconTint: primaryPurple,
                  title: 'No outputs saved yet',
                  subtitle:
                      'Generate the first node map here so the source-to-output flow is grounded on this note.',
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _isGeneratingMap ? null : _generateNodeMap,
                      child: const Text('Generate Node Map'),
                    ),
                  ),
                )
              else
                Column(
                  children: savedMaps
                      .map(
                        (map) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _OutputCard(
                            title: map.title,
                            subtitle: _formatDate(map.updatedAt),
                            tag: map.isPinned ? 'Pinned map' : 'Node map',
                            icon: Icons.account_tree_outlined,
                            onTap: () => _openGeneratedMap(map),
                          ),
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          color: textGrey.withValues(alpha: 0.82),
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compactWritingChrome =
        keyboardOpen && _currentTab == _NoteWorkspaceTab.notes && !_isReadMode;

    return PopScope(
      canPop: !_hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _attemptCloseEditor();
      },
      child: Scaffold(
        backgroundColor: darkCanvas,
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Row(
                      children: [
                        _HeaderIconButton(
                          icon: Icons.arrow_back_rounded,
                          onPressed: _attemptCloseEditor,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (!compactWritingChrome &&
                                  _currentTab != _NoteWorkspaceTab.notes) ...[
                                const SizedBox(height: 2),
                                Text(
                                  _currentTab == _NoteWorkspaceTab.sources
                                      ? 'Source material'
                                      : 'Studio outputs',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textGrey.withValues(alpha: 0.82),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        _HeaderIconButton(
                          icon: Icons.more_horiz_rounded,
                          onPressed: _showNoteActions,
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _isSaving || !_hasUnsavedChanges
                              ? null
                              : () => _saveNote(),
                          style: TextButton.styleFrom(
                            backgroundColor: _hasUnsavedChanges
                                ? primaryPurple.withValues(alpha: 0.14)
                                : Colors.white.withValues(alpha: 0.04),
                            foregroundColor: _hasUnsavedChanges
                                ? primaryPurple
                                : textGrey.withValues(alpha: 0.72),
                            disabledBackgroundColor: Colors.white.withValues(
                              alpha: 0.04,
                            ),
                            disabledForegroundColor: textGrey.withValues(
                              alpha: 0.72,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: primaryPurple,
                                  ),
                                )
                              : Text(
                                  _hasUnsavedChanges ? 'Save' : 'Saved',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                  if (!compactWritingChrome) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      child: _ContextMetaRow(labels: _topMetaLabels()),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: _buildBody(),
                    ),
                  ),
                ],
              ),
              if (_workspaceNotice != null)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: _WorkspaceNoticeCard(
                    notice: _workspaceNotice!,
                    onDismiss: _dismissWorkspaceNotice,
                  ),
                ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              compactWritingChrome ? 4 : 6,
              12,
              compactWritingChrome ? 8 : 10,
            ),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: darkPanelRaised,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: compactWritingChrome ? 10 : 12,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _TabButton(
                      icon: Icons.folder_open_outlined,
                      label: 'Sources',
                      isSelected: _currentTab == _NoteWorkspaceTab.sources,
                      onTap: () => _switchTab(_NoteWorkspaceTab.sources),
                    ),
                  ),
                  Expanded(
                    child: _TabButton(
                      icon: Icons.edit_note_rounded,
                      label: 'Notes',
                      isSelected: _currentTab == _NoteWorkspaceTab.notes,
                      onTap: () => _switchTab(_NoteWorkspaceTab.notes),
                    ),
                  ),
                  Expanded(
                    child: _TabButton(
                      icon: Icons.auto_awesome_outlined,
                      label: 'Studio',
                      isSelected: _currentTab == _NoteWorkspaceTab.studio,
                      onTap: () => _switchTab(_NoteWorkspaceTab.studio),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.05),
        foregroundColor: Colors.white,
        minimumSize: const Size(44, 44),
      ),
      icon: Icon(icon),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({
    required this.isReadMode,
    required this.onReadTap,
    required this.onEditTap,
  });

  final bool isReadMode;
  final VoidCallback onReadTap;
  final VoidCallback onEditTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModeToggleChip(
            label: 'Read',
            isSelected: isReadMode,
            onTap: onReadTap,
          ),
          const SizedBox(width: 2),
          _ModeToggleChip(
            label: 'Edit',
            isSelected: !isReadMode,
            onTap: onEditTap,
          ),
        ],
      ),
    );
  }
}

class _ModeToggleChip extends StatelessWidget {
  const _ModeToggleChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Center(
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? _NoteEditorScreenState.primaryPurple
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected
                      ? _NoteEditorScreenState.darkCanvas
                      : _NoteEditorScreenState.textGrey,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white10),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: _NoteEditorScreenState.textGrey,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ContextMetaRow extends StatelessWidget {
  const _ContextMetaRow({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) {
      return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: labels.map((label) => _MetaChip(label: label)).toList(),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.iconTint,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final IconData icon;
  final Color iconTint;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _NoteEditorScreenState.darkPanel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: iconTint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: iconTint.withValues(alpha: 0.18)),
                ),
                child: Icon(icon, color: iconTint, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: _NoteEditorScreenState.textGrey.withValues(
                          alpha: 0.82,
                        ),
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (child is! SizedBox) ...[const SizedBox(height: 18), child],
        ],
      ),
    );
  }
}

class _WorkspaceNoticeCard extends StatelessWidget {
  const _WorkspaceNoticeCard({required this.notice, required this.onDismiss});

  final _WorkspaceNoticeState notice;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: _NoteEditorScreenState.darkPanelRaised,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white10),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.24),
              blurRadius: 18,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: notice.iconTint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: notice.iconTint.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Icon(notice.icon, color: notice.iconTint, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notice.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        notice.message,
                        style: TextStyle(
                          color: _NoteEditorScreenState.textGrey.withValues(
                            alpha: 0.88,
                          ),
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: onDismiss,
                  style: IconButton.styleFrom(
                    foregroundColor: _NoteEditorScreenState.textGrey,
                    backgroundColor: Colors.white.withValues(alpha: 0.04),
                    minimumSize: const Size(36, 36),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
            if (notice.actionLabel != null && notice.onAction != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: notice.onAction,
                  style: TextButton.styleFrom(
                    backgroundColor: _NoteEditorScreenState.primaryPurple,
                    foregroundColor: _NoteEditorScreenState.darkCanvas,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    notice.actionLabel!,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StudioActionCard extends StatelessWidget {
  const _StudioActionCard({
    required this.icon,
    required this.iconTint,
    required this.title,
    required this.subtitle,
    required this.statusLabel,
    this.primaryActionLabel,
    this.onPrimaryAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.isBusy = false,
  });

  final IconData icon;
  final Color iconTint;
  final String title;
  final String subtitle;
  final String statusLabel;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final hasActions =
        primaryActionLabel != null || secondaryActionLabel != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _NoteEditorScreenState.darkPanel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconTint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: iconTint.withValues(alpha: 0.16)),
                ),
                child: Icon(icon, color: iconTint, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: _NoteEditorScreenState.textGrey.withValues(
                          alpha: 0.82,
                        ),
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _MetaChip(label: statusLabel),
          if (hasActions) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (primaryActionLabel != null)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onPrimaryAction,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _NoteEditorScreenState.primaryPurple,
                        foregroundColor: _NoteEditorScreenState.darkCanvas,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _NoteEditorScreenState.darkCanvas,
                              ),
                            )
                          : Text(
                              primaryActionLabel!,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                if (primaryActionLabel != null && secondaryActionLabel != null)
                  const SizedBox(width: 10),
                if (secondaryActionLabel != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onSecondaryAction,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white12),
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        secondaryActionLabel!,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _OutputCard extends StatelessWidget {
  const _OutputCard({
    required this.title,
    required this.subtitle,
    required this.tag,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String tag;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _NoteEditorScreenState.darkPanel,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _NoteEditorScreenState.primaryPurple.withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  icon,
                  color: _NoteEditorScreenState.primaryPurple,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: _NoteEditorScreenState.textGrey.withValues(
                          alpha: 0.78,
                        ),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _MetaChip(label: tag),
                  const SizedBox(height: 10),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: _NoteEditorScreenState.textGrey,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetActionTile extends StatelessWidget {
  const _SheetActionTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.iconColor,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tint = iconColor ?? _NoteEditorScreenState.primaryPurple;

    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: tint, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            color: _NoteEditorScreenState.textGrey.withValues(
                              alpha: 0.82,
                            ),
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: _NoteEditorScreenState.textGrey,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionDialog extends StatelessWidget {
  const _ActionDialog({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.content,
    required this.actions,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final Widget content;
  final List<_DialogButtonSpec> actions;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
        decoration: BoxDecoration(
          color: _NoteEditorScreenState.darkPanelRaised,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: accentColor.withValues(alpha: 0.18)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 22,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Icon(icon, color: accentColor, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _NoteEditorScreenState.darkCanvas.withValues(
                  alpha: 0.78,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
              ),
              child: content,
            ),
            const SizedBox(height: 22),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final action in actions) _DialogActionButton(spec: action),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogButtonSpec {
  const _DialogButtonSpec({
    required this.label,
    required this.onPressed,
    this.isPrimary = false,
    this.isDestructive = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isPrimary;
  final bool isDestructive;
}

class _DialogActionButton extends StatelessWidget {
  const _DialogActionButton({required this.spec});

  final _DialogButtonSpec spec;

  @override
  Widget build(BuildContext context) {
    final backgroundColor = spec.isDestructive
        ? const Color(0xFFC95858)
        : (spec.isPrimary
              ? _NoteEditorScreenState.primaryPurple
              : Colors.transparent);
    final foregroundColor = spec.isDestructive
        ? Colors.white
        : (spec.isPrimary
              ? _NoteEditorScreenState.darkCanvas
              : _NoteEditorScreenState.primaryPurple);

    return TextButton(
      onPressed: spec.onPressed,
      style: TextButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      child: Text(
        spec.label,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _BusyOverlayState {
  const _BusyOverlayState({
    required this.title,
    required this.message,
    this.canCancel = false,
    this.cancelLabel = 'Cancel',
    this.onCancel,
  });

  final String title;
  final String message;
  final bool canCancel;
  final String cancelLabel;
  final VoidCallback? onCancel;
}

class _BusyOverlayCard extends StatelessWidget {
  const _BusyOverlayCard({required this.state});

  final _BusyOverlayState state;

  @override
  Widget build(BuildContext context) {
    final messageLines = state.message
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    final primaryLine = messageLines.isEmpty ? '' : messageLines.first;
    final secondaryLine = messageLines.length > 1 ? messageLines[1] : null;
    final tertiaryLine = messageLines.length > 2
        ? messageLines.skip(2).join(' ')
        : null;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: _NoteEditorScreenState.darkPanelRaised,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white10),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 20,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: _NoteEditorScreenState.primaryPurple,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              state.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            if (primaryLine.isNotEmpty)
              Text(
                primaryLine,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _NoteEditorScreenState.textGrey.withValues(alpha: 0.9),
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
            if (secondaryLine != null) ...[
              const SizedBox(height: 6),
              Text(
                secondaryLine,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (tertiaryLine != null) ...[
              const SizedBox(height: 6),
              Text(
                tertiaryLine,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _NoteEditorScreenState.textGrey.withValues(
                    alpha: 0.78,
                  ),
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
            if (state.canCancel && state.onCancel != null) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: state.onCancel,
                style: TextButton.styleFrom(
                  foregroundColor: _NoteEditorScreenState.softGold,
                  backgroundColor: Colors.white.withValues(alpha: 0.04),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: _NoteEditorScreenState.softGold.withValues(
                        alpha: 0.16,
                      ),
                    ),
                  ),
                ),
                child: Text(
                  state.cancelLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SourceReaderScreen extends StatefulWidget {
  const _SourceReaderScreen({
    required this.sourceLabel,
    required this.pages,
    required this.initialPageIndex,
    required this.readablePageCount,
  });

  final String sourceLabel;
  final List<NotePdfPage> pages;
  final int initialPageIndex;
  final int readablePageCount;

  @override
  State<_SourceReaderScreen> createState() => _SourceReaderScreenState();
}

class _SourceReaderScreenState extends State<_SourceReaderScreen> {
  final _scrollController = ScrollController();
  late int _currentPageIndex;

  NotePdfPage get _currentPage => widget.pages[_currentPageIndex];

  @override
  void initState() {
    super.initState();
    _currentPageIndex = widget.initialPageIndex.clamp(
      0,
      widget.pages.length - 1,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _resetReaderScroll() {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo(0);
  }

  void _moveToPage(int nextIndex) {
    if (nextIndex < 0 || nextIndex >= widget.pages.length) {
      return;
    }

    setState(() {
      _currentPageIndex = nextIndex;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _resetReaderScroll();
    });
  }

  Future<void> _openPageFinder() async {
    final controller = TextEditingController(text: '${_currentPage.number}');

    final selectedPage = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return _ActionDialog(
          icon: Icons.find_in_page_outlined,
          accentColor: _NoteEditorScreenState.softGold,
          title: 'Jump to page',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enter a page number between 1 and ${widget.pages.length}. ${widget.readablePageCount} readable pages were extracted from this source.',
                style: TextStyle(
                  color: _NoteEditorScreenState.textGrey.withValues(
                    alpha: 0.88,
                  ),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Page number',
                  hintStyle: TextStyle(
                    color: _NoteEditorScreenState.textGrey.withValues(
                      alpha: 0.45,
                    ),
                  ),
                  filled: true,
                  fillColor: _NoteEditorScreenState.darkCanvas,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 15,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: _NoteEditorScreenState.softGold.withValues(
                        alpha: 0.18,
                      ),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(
                      color: _NoteEditorScreenState.softGold,
                    ),
                  ),
                ),
                onSubmitted: (value) {
                  final parsed = int.tryParse(value.trim());
                  Navigator.pop(dialogContext, parsed);
                },
              ),
            ],
          ),
          actions: [
            _DialogButtonSpec(
              label: 'Cancel',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            _DialogButtonSpec(
              label: 'Go',
              isPrimary: true,
              onPressed: () => Navigator.pop(
                dialogContext,
                int.tryParse(controller.text.trim()),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || selectedPage == null) {
      return;
    }

    if (selectedPage < 1 || selectedPage > widget.pages.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Enter a page between 1 and ${widget.pages.length}.'),
        ),
      );
      return;
    }

    _moveToPage(selectedPage - 1);
  }

  void _close({_SourceReaderAction? action}) {
    Navigator.pop(
      context,
      _SourceReaderResult(selectedPageIndex: _currentPageIndex, action: action),
    );
  }

  @override
  Widget build(BuildContext context) {
    final readerStage = const Color(0xFF171513);
    final documentSurface = const Color(0xFF1D1A17);
    final documentBorder = _NoteEditorScreenState.softGold.withValues(
      alpha: 0.12,
    );
    final text = _currentPage.text.trim();
    final hasReadableText = text.isNotEmpty;
    final displayText = text;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _close();
      },
      child: Scaffold(
        backgroundColor: _NoteEditorScreenState.darkCanvas,
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            decoration: BoxDecoration(
              color: const Color(0xFF171615),
              border: Border(
                top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.26),
                  blurRadius: 14,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _ReaderDockButton(
                        label: 'Previous',
                        icon: Icons.arrow_back_ios_new_rounded,
                        onPressed: _currentPageIndex <= 0
                            ? null
                            : () => _moveToPage(_currentPageIndex - 1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReaderPageFinderButton(
                        label: 'Page ${_currentPage.number}',
                        subtitle: 'Jump',
                        onPressed: _openPageFinder,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReaderDockButton(
                        label: 'Next',
                        icon: Icons.arrow_forward_ios_rounded,
                        reverse: true,
                        onPressed: _currentPageIndex >= widget.pages.length - 1
                            ? null
                            : () => _moveToPage(_currentPageIndex + 1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _close(action: _SourceReaderAction.append),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _NoteEditorScreenState.primaryPurple,
                          foregroundColor: _NoteEditorScreenState.darkCanvas,
                          minimumSize: const Size.fromHeight(42),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.playlist_add_rounded, size: 17),
                        label: const Text(
                          'Append to Notes',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _close(action: _SourceReaderAction.replace),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(42),
                          side: BorderSide(
                            color: _NoteEditorScreenState.softGold.withValues(
                              alpha: 0.26,
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: Icon(
                          Icons.swap_horiz_rounded,
                          color: _NoteEditorScreenState.softGold,
                          size: 17,
                        ),
                        label: const Text(
                          'Replace Notes',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Row(
                  children: [
                    _HeaderIconButton(
                      icon: Icons.arrow_back_rounded,
                      onPressed: _close,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.sourceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Document reader',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _NoteEditorScreenState.textGrey.withValues(
                                alpha: 0.82,
                              ),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    _ReaderPageBadge(
                      currentPage: _currentPage.number,
                      totalPages: widget.pages.length,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _MetaChip(
                            label: '${_currentPage.wordCount} page words',
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Colors.white10),
                            ),
                            child: Text(
                              hasReadableText
                                  ? 'Extracted page view'
                                  : 'Unreadable page',
                              style: TextStyle(
                                color: _NoteEditorScreenState.textGrey
                                    .withValues(alpha: 0.84),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                          decoration: BoxDecoration(
                            color: readerStage,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.white10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.18),
                                blurRadius: 14,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    16,
                                    16,
                                    16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: documentSurface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: documentBorder),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.14,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              color: _NoteEditorScreenState
                                                  .softGold,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            'Page ${_currentPage.number}',
                                            style: TextStyle(
                                              color: _NoteEditorScreenState
                                                  .softGold,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            hasReadableText
                                                ? 'Extracted text'
                                                : 'No readable text',
                                            style: TextStyle(
                                              color: Colors.white.withValues(
                                                alpha: 0.42,
                                              ),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Divider(
                                        color: Colors.white.withValues(
                                          alpha: 0.08,
                                        ),
                                        height: 1,
                                      ),
                                      const SizedBox(height: 14),
                                      Expanded(
                                        child: hasReadableText
                                            ? Scrollbar(
                                                controller: _scrollController,
                                                thumbVisibility: true,
                                                child: SingleChildScrollView(
                                                  controller: _scrollController,
                                                  padding:
                                                      const EdgeInsets.only(
                                                        right: 6,
                                                      ),
                                                  child: SelectableText(
                                                    displayText,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.96,
                                                          ),
                                                      fontSize: 15.5,
                                                      height: 1.72,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : Center(
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                      ),
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .text_snippet_outlined,
                                                        color: Colors.white
                                                            .withValues(
                                                              alpha: 0.38,
                                                            ),
                                                        size: 28,
                                                      ),
                                                      const SizedBox(
                                                        height: 10,
                                                      ),
                                                      Text(
                                                        'This page does not contain readable extracted text.',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: TextStyle(
                                                          color:
                                                              _NoteEditorScreenState
                                                                  .textGrey
                                                                  .withValues(
                                                                    alpha: 0.88,
                                                                  ),
                                                          fontSize: 13,
                                                          height: 1.45,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 6),
                                                      Text(
                                                        'Move to another page or jump directly to a page with readable text.',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: TextStyle(
                                                          color: Colors.white
                                                              .withValues(
                                                                alpha: 0.5,
                                                              ),
                                                          fontSize: 11.5,
                                                          height: 1.45,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReaderPageBadge extends StatelessWidget {
  const _ReaderPageBadge({required this.currentPage, required this.totalPages});

  final int currentPage;
  final int totalPages;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _NoteEditorScreenState.softGold.withValues(alpha: 0.16),
        ),
      ),
      child: Text(
        'Page $currentPage/$totalPages',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ReaderDockButton extends StatelessWidget {
  const _ReaderDockButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.reverse = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: disabled
            ? _NoteEditorScreenState.textGrey.withValues(alpha: 0.42)
            : Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.03),
        disabledForegroundColor: _NoteEditorScreenState.textGrey.withValues(
          alpha: 0.42,
        ),
        disabledBackgroundColor: Colors.white.withValues(alpha: 0.03),
        minimumSize: const Size.fromHeight(42),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(
          color: Colors.white.withValues(alpha: disabled ? 0.05 : 0.1),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: reverse
            ? [
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(icon, size: 16),
              ]
            : [
                Icon(icon, size: 16),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ],
      ),
    );
  }
}

class _ReaderPageFinderButton extends StatelessWidget {
  const _ReaderPageFinderButton({
    required this.label,
    required this.subtitle,
    required this.onPressed,
  });

  final String label;
  final String subtitle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: _NoteEditorScreenState.softGold.withValues(
          alpha: 0.08,
        ),
        minimumSize: const Size.fromHeight(42),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(
          color: _NoteEditorScreenState.softGold.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.find_in_page_outlined,
            color: _NoteEditorScreenState.softGold,
            size: 17,
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  color: _NoteEditorScreenState.textGrey.withValues(
                    alpha: 0.78,
                  ),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? _NoteEditorScreenState.primaryPurple
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: isSelected
                    ? _NoteEditorScreenState.darkCanvas
                    : _NoteEditorScreenState.textGrey,
                size: 18,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  color: isSelected
                      ? _NoteEditorScreenState.darkCanvas
                      : _NoteEditorScreenState.textGrey,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlowLine extends StatelessWidget {
  const _FlowLine({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(top: 5),
          decoration: const BoxDecoration(
            color: _NoteEditorScreenState.primaryPurple,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: '$title: ',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(
                  text: '',
                  style: TextStyle(
                    color: _NoteEditorScreenState.textGrey,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                TextSpan(
                  text: detail,
                  style: const TextStyle(
                    color: _NoteEditorScreenState.textGrey,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
