import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/app/nexus_navigation.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/features/ai/data/ai_map_repository.dart';
import 'package:nexus/features/ai/data/ai_quiz_repository.dart';
import 'package:nexus/features/ai/data/ai_slides_repository.dart';
import 'package:nexus/features/generation/application/generation_job_controller.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/generated_map_screen.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/note_quiz_source_resolver.dart';
import 'package:nexus/features/notes/data/note_slide_source_resolver.dart';
import 'package:nexus/features/notes/data/note_pdf_export_service.dart';
import 'package:nexus/features/notes/data/note_pdf_import_service.dart';
import 'package:nexus/features/notes/data/note_pdf_local_cache_paths.dart';
import 'package:nexus/features/notes/data/note_pdf_storage_service.dart';
import 'package:nexus/features/notes/data/note_translation_service.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';
import 'package:nexus/features/notes/data/source_text_draft_merge.dart';
import 'package:nexus/features/notes/presentation/note_read_tag_segments.dart';
import 'package:nexus/features/notes/presentation/note_tag_editing.dart';
import 'package:nexus/features/notes/presentation/widgets/note_action_dialog.dart';
import 'package:nexus/features/notes/presentation/widgets/note_meta_widgets.dart';
import 'package:nexus/features/notes/presentation/widgets/source_reader_screen.dart';
import 'package:nexus/features/quiz/data/quiz_model.dart';
import 'package:nexus/features/quiz/data/quiz_repository.dart';
import 'package:nexus/features/quiz/presentation/quiz_screen.dart';
import 'package:nexus/features/slides/data/slide_deck_model.dart';
import 'package:nexus/features/slides/data/slide_deck_repository.dart';
import 'package:nexus/features/slides/presentation/slide_deck_screen.dart';
import 'package:nexus/features/speech_capture/data/speech_capture_service.dart';
import 'package:nexus/features/speech_capture/data/speech_transcript_formatter.dart';
import 'package:nexus/features/speech_capture/presentation/speech_capture_screen.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/features/tags/data/tags_repository.dart';
import 'package:nexus/shared/widgets/nexus_icon.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';
import 'package:nexus/shared/widgets/nexus_success_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum _NoteWorkspaceTab { sources, notes, studio }

enum _EditorExitAction { cancel, discard, save }

enum _ImportedPdfAction { sourceOnly, replace, append }

class _BusyOverlayCancelled implements Exception {
  const _BusyOverlayCancelled();
}

enum NoteEditorGeneratedArrivalType { map, quiz, slides }

class NoteEditorGeneratedArrival {
  const NoteEditorGeneratedArrival.map(this.map)
    : type = NoteEditorGeneratedArrivalType.map,
      quiz = null,
      deck = null;

  const NoteEditorGeneratedArrival.quiz(this.quiz)
    : type = NoteEditorGeneratedArrivalType.quiz,
      map = null,
      deck = null;

  const NoteEditorGeneratedArrival.slides(this.deck)
    : type = NoteEditorGeneratedArrivalType.slides,
      map = null,
      quiz = null;

  final NoteEditorGeneratedArrivalType type;
  final MapModel? map;
  final QuizModel? quiz;
  final SlideDeckModel? deck;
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
  const NoteEditorScreen({
    super.key,
    this.note,
    this.arrivalMessage,
    this.openStudioOnStart = false,
    this.generatedArrival,
  });

  final NoteModel? note;
  final String? arrivalMessage;
  final bool openStudioOnStart;
  final NoteEditorGeneratedArrival? generatedArrival;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  static const String _pdfCategoryPrefix = 'PDF: ';
  static const String _dismissedStudyHintNoteIdsKey =
      'paladia.dismissed_refined_study_hint_note_ids';
  static const Color primaryPurple = NexusColors.noteLavender;
  static const Color softGold = NexusColors.sourceAmber;
  static const Color accentMagenta = NexusColors.studioMagenta;
  static const Color noteLavender = NexusColors.noteLavender;
  static const Color danger = NexusColors.danger;

  final _notesRepository = const NotesRepository();
  final _mapsRepository = const MapsRepository();
  final _quizRepository = const QuizRepository();
  final _slideDeckRepository = const SlideDeckRepository();
  final _tagsRepository = const TagsRepository();
  final _aiMapRepository = const AiMapRepository();
  final _aiQuizRepository = const AiQuizRepository();
  final _aiSlidesRepository = const AiSlidesRepository();
  final _generationController = GenerationJobController.instance;
  final _quizSourceResolver = const NoteQuizSourceResolver();
  final _slideSourceResolver = const NoteSlideSourceResolver();
  final _translationService = NoteTranslationService();
  final _pdfExportService = const NotePdfExportService();
  final _pdfImportService = const NotePdfImportService();
  final _pdfStorageService = const NotePdfStorageService();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _contentFocusNode = FocusNode();
  final ValueNotifier<_BusyOverlayState?> _busyOverlayNotifier =
      ValueNotifier<_BusyOverlayState?>(null);

  NoteModel? _currentNote;
  Future<List<MapModel>>? _noteMapsFuture;
  Future<List<QuizModel>>? _noteQuizzesFuture;
  Future<List<SlideDeckModel>>? _noteSlideDecksFuture;
  List<TagModel> _availableTags = const <TagModel>[];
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
  SpeechCaptureState _speechCaptureState = const SpeechCaptureState.idle();
  Duration _speechCaptureElapsed = Duration.zero;
  bool _isSaving = false;
  bool _isDeletingNote = false;
  bool _isTranslating = false;
  bool _isExportingPdf = false;
  bool _isImportingPdf = false;
  bool _isExitPromptOpen = false;
  bool _isReadMode = false;
  bool _isFreshNoteSession = false;
  bool _isRefinedStudyHintDismissed = false;
  final Set<String> _dismissedStudyHintNoteIds = <String>{};
  bool _isApplyingSystemTitle = false;
  bool _isApplyingTagEdit = false;
  TextEditingValue _lastContentEditingValue = TextEditingValue.empty;
  _NoteWorkspaceTab _currentTab = _NoteWorkspaceTab.notes;
  _WorkspaceNoticeState? _workspaceNotice;
  ActiveTagQuery? _activeTagQuery;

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
        _isDeletingNote ||
        _isTranslating ||
        _isExportingPdf ||
        _isImportingPdf ||
        _busyOverlayNotifier.value != null;
  }

  bool get _hasActiveGenerationJob => _generationController.hasActiveJob;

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

  bool get _shouldShowRefinedStudyHint =>
      !_isRefinedStudyHintDismissed &&
      (_isFreshNoteSession || _hasImportedPdfSource);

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

  bool get _shouldShowTagSuggestions {
    return _activeTagQuery != null &&
        !_isReadMode &&
        _currentTab == _NoteWorkspaceTab.notes &&
        _contentFocusNode.hasFocus;
  }

  List<String> get _tagSuggestionNames {
    final query = _activeTagQuery;
    if (!_shouldShowTagSuggestions || query == null) {
      return const <String>[];
    }

    return NoteTagEditing.filterTagNames(
      tagNames: _availableTags.map((tag) => tag.name),
      partial: query.partial,
    );
  }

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
    _isFreshNoteSession = widget.note == null;
    _isReadMode = widget.note != null;
    if (widget.openStudioOnStart || widget.generatedArrival != null) {
      _currentTab = _NoteWorkspaceTab.studio;
    }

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
      _noteQuizzesFuture = _quizRepository.fetchQuizzesForNote(note.id);
      _noteSlideDecksFuture = _slideDeckRepository.fetchDecksForNote(note.id);
      unawaited(_hydrateStoredReaderCache());
    }
    _lastContentEditingValue = _contentController.value;

    _titleController.addListener(_handleTitleChanged);
    _titleController.addListener(_handleDraftChanged);
    _contentController.addListener(_handleContentChanged);
    _contentFocusNode.addListener(_handleContentFocusChanged);
    _generationController.addListener(_handleGenerationJobChanged);
    unawaited(_loadAvailableTags());
    unawaited(_loadDismissedStudyHintNoteIds());

    final generatedArrival = widget.generatedArrival;
    final arrivalMessage = widget.arrivalMessage;
    if (generatedArrival != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_showGeneratedArrivalSuccess(generatedArrival));
      });
    } else if (arrivalMessage != null && arrivalMessage.trim().isNotEmpty) {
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
    _contentController.removeListener(_handleContentChanged);
    _contentFocusNode.removeListener(_handleContentFocusChanged);
    _generationController.removeListener(_handleGenerationJobChanged);
    _titleController.dispose();
    _contentController.dispose();
    _contentFocusNode.dispose();
    _busyOverlayNotifier.dispose();
    _translationService.dispose();
    super.dispose();
  }

  void _handleDraftChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _handleGenerationJobChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _handleContentChanged() {
    if (!mounted) return;

    final currentValue = _contentController.value;
    if (!_isApplyingTagEdit) {
      final expandedValue = NoteTagEditing.expandOpeningBrackets(
        previous: _lastContentEditingValue,
        current: currentValue,
      );
      if (expandedValue != null) {
        _isApplyingTagEdit = true;
        _contentController.value = expandedValue;
        _isApplyingTagEdit = false;
        _lastContentEditingValue = expandedValue;
        return;
      }
    }

    _lastContentEditingValue = currentValue;
    final nextQuery = NoteTagEditing.findActiveTagQuery(currentValue);
    setState(() {
      _activeTagQuery = nextQuery;
    });
  }

  void _handleContentFocusChanged() {
    if (!mounted || _contentFocusNode.hasFocus || _activeTagQuery == null) {
      return;
    }

    setState(() {
      _activeTagQuery = null;
    });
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

  void _dismissRefinedStudyHint() {
    final noteId = _currentNote?.id;
    setState(() {
      _isRefinedStudyHintDismissed = true;
      if (noteId != null) {
        _dismissedStudyHintNoteIds.add(noteId);
      }
    });
    if (noteId != null) {
      unawaited(_persistDismissedStudyHintNoteIds());
    }
  }

  Future<void> _loadDismissedStudyHintNoteIds() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final dismissedIds = preferences.getStringList(
            _dismissedStudyHintNoteIdsKey,
          ) ??
          const <String>[];
      if (!mounted) return;

      final currentNoteId = _currentNote?.id;
      setState(() {
        _dismissedStudyHintNoteIds.addAll(dismissedIds);
        if (currentNoteId != null &&
            _dismissedStudyHintNoteIds.contains(currentNoteId)) {
          _isRefinedStudyHintDismissed = true;
        }
      });
    } catch (_) {
      // Guidance remains visible if local preferences are unavailable.
    }
  }

  Future<void> _persistDismissedStudyHintNoteIds() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setStringList(
        _dismissedStudyHintNoteIdsKey,
        _dismissedStudyHintNoteIds.toList(growable: false),
      );
    } catch (_) {
      // Keep the local dismissal for the current editor session.
    }
  }

  Future<void> _loadAvailableTags() async {
    try {
      final tags = await _tagsRepository.fetchTags();
      if (!mounted) return;
      setState(() {
        _availableTags = tags;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _availableTags = const <TagModel>[];
      });
    }
  }

  void _applyTagSuggestion(String tagName) {
    final currentValue = _contentController.value;
    final query =
        NoteTagEditing.findActiveTagQuery(currentValue) ?? _activeTagQuery;
    if (query == null) return;

    final nextValue = NoteTagEditing.replaceActiveTagQuery(
      value: currentValue,
      query: query,
      tagName: tagName,
    );

    _isApplyingTagEdit = true;
    _contentController.value = nextValue;
    _isApplyingTagEdit = false;
    _lastContentEditingValue = nextValue;
    _contentFocusNode.requestFocus();

    if (!mounted) return;
    setState(() {
      _activeTagQuery = NoteTagEditing.findActiveTagQuery(nextValue);
    });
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
    return showModalBottomSheet<_ImportedPdfAction>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _ImportedPdfActionSheet(
          imported: imported,
          hasExistingNoteText: _wordCount > 0,
          onSelected: (action) => Navigator.pop(sheetContext, action),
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

  bool _canStartGeneration() {
    if (!_generationController.canStartJob) {
      _showMessage('Wait for the current generation to finish first.');
      return false;
    }
    return true;
  }

  bool get _isCurrentWorkspaceRoute {
    if (!mounted) {
      return false;
    }
    return ModalRoute.of(context)?.isCurrent ?? false;
  }

  Future<void> _showGeneratedArrivalSuccess(
    NoteEditorGeneratedArrival arrival,
  ) async {
    switch (arrival.type) {
      case NoteEditorGeneratedArrivalType.map:
        final map = arrival.map;
        if (map != null) {
          await _showGeneratedMapSuccess(map);
        }
      case NoteEditorGeneratedArrivalType.quiz:
        final quiz = arrival.quiz;
        if (quiz != null) {
          await _showGeneratedQuizSuccess(quiz);
        }
      case NoteEditorGeneratedArrivalType.slides:
        final deck = arrival.deck;
        if (deck != null) {
          await _showGeneratedSlidesSuccess(deck);
        }
    }
  }

  void _openGeneratedArrival(
    NoteModel note,
    NoteEditorGeneratedArrival arrival,
  ) {
    if (_isCurrentWorkspaceRoute) {
      unawaited(_showGeneratedArrivalSuccess(arrival));
      return;
    }

    nexusNavigatorKey.currentState?.push(
      buildNexusWorkspaceRoute(
        NoteEditorScreen(
          note: note,
          openStudioOnStart: true,
          generatedArrival: arrival,
        ),
      ),
    );
  }

  Future<void> _showGeneratedMapSuccess(MapModel map) async {
    if (!mounted) return;
    _dismissWorkspaceNotice();
    _reloadNoteOutputs();
    setState(() {
      _currentTab = _NoteWorkspaceTab.studio;
    });
    final openMap = await showNexusSuccessSheet(
      context: context,
      title: 'Node map generated',
      message:
          '${map.title} is saved to this workspace. Open it now to review the generated concepts and evidence.',
      accent: accentMagenta,
      iconAsset: NexusIcons.star,
      primaryLabel: 'Open map',
      secondaryLabel: 'Stay in Studio',
    );
    if (!mounted) return;
    if (openMap != false) {
      await _openGeneratedMap(map);
    }
  }

  Future<void> _showGeneratedQuizSuccess(QuizModel quiz) async {
    if (!mounted) return;
    _dismissWorkspaceNotice();
    _reloadNoteOutputs();
    setState(() {
      _currentTab = _NoteWorkspaceTab.studio;
    });
    final openQuiz = await showNexusSuccessSheet(
      context: context,
      title: 'Quiz generated',
      message:
          '${quiz.title} is saved to this workspace. Open it now to answer questions and review source-backed explanations.',
      accent: accentMagenta,
      iconAsset: NexusIcons.star,
      primaryLabel: 'Open quiz',
      secondaryLabel: 'Stay in Studio',
    );
    if (!mounted) return;
    if (openQuiz != false) {
      await _openQuiz(quiz);
    }
  }

  Future<void> _showGeneratedSlidesSuccess(SlideDeckModel deck) async {
    if (!mounted) return;
    _dismissWorkspaceNotice();
    _reloadNoteOutputs();
    setState(() {
      _currentTab = _NoteWorkspaceTab.studio;
    });
    final openDeck = await showNexusSuccessSheet(
      context: context,
      title: 'Slides generated',
      message:
          '${deck.title} is saved to this workspace. Open it now to review the revision deck and source evidence.',
      accent: accentMagenta,
      iconAsset: NexusIcons.star,
      primaryLabel: 'Open slides',
      secondaryLabel: 'Stay in Studio',
    );
    if (!mounted) return;
    if (openDeck != false) {
      await _openSlideDeck(deck);
    }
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
    await _applyImportedPdfToWorkspace(imported, action: action);
  }

  void _reloadNoteOutputs() {
    final note = _currentNote;
    if (note == null) return;
    setState(() {
      _noteMapsFuture = _mapsRepository.fetchMapsForNote(note.id);
      _noteQuizzesFuture = _quizRepository.fetchQuizzesForNote(note.id);
      _noteSlideDecksFuture = _slideDeckRepository.fetchDecksForNote(note.id);
    });
  }

  void _dismissKeyboard() {
    FocusScope.of(context).unfocus();
    if (_activeTagQuery != null) {
      setState(() {
        _activeTagQuery = null;
      });
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showGenerationBackgroundMessage() {
    showNexusSnackBar(
      'Generation continues in the background. Use the floating status to return to Studio.',
    );
  }

  Future<void> _startSpeechCapture() async {
    if (_isAnyBlockingAction) {
      _showMessage('Wait for the current action to finish first.');
      return;
    }

    _dismissKeyboard();
    final result = await Navigator.push<SpeechCaptureScreenResult>(
      context,
      MaterialPageRoute(
        builder: (_) => SpeechCaptureScreen(
          initialTranscript: _speechCaptureState.transcript,
        ),
      ),
    );
    if (!mounted || result == null) {
      return;
    }

    setState(() {
      _speechCaptureElapsed = result.elapsed;
      _speechCaptureState = SpeechCaptureState(
        status: SpeechCaptureStatus.idle,
        transcript: result.transcript,
        isFinal: true,
      );
    });
  }

  void _clearSpeechCaptureDraft() {
    setState(() {
      _speechCaptureElapsed = Duration.zero;
      _speechCaptureState = const SpeechCaptureState.idle();
    });
  }

  bool _syncSourceTextIntoNoteDraft({
    required String text,
    required bool replace,
    required String emptyMessage,
  }) {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) {
      _showMessage(emptyMessage);
      return false;
    }

    final nextContent = SourceTextDraftMerge.compose(
      currentContent: _contentController.text,
      sourceText: trimmedText,
      replace: replace,
    );

    setState(() {
      _contentController.text = nextContent;
      _contentController.selection = TextSelection.collapsed(
        offset: _contentController.text.length,
      );
      _currentTab = _NoteWorkspaceTab.notes;
      _isReadMode = false;
    });

    return true;
  }

  void _syncSpeechCaptureDraftIntoNote({required bool replace}) {
    final synced = _syncSourceTextIntoNoteDraft(
      text: SpeechTranscriptFormatter.format(_speechCaptureState.transcript),
      replace: replace,
      emptyMessage: 'Capture a transcript before moving it into Notes.',
    );
    if (!synced) {
      return;
    }

    setState(() {
      _speechCaptureElapsed = Duration.zero;
      _speechCaptureState = const SpeechCaptureState.idle();
    });

    _showMessage(
      replace
          ? 'Speech transcript replaced the note draft.'
          : 'Speech transcript appended to the note draft.',
    );
  }

  void _appendSpeechCaptureDraft() {
    _syncSpeechCaptureDraftIntoNote(replace: false);
  }

  void _replaceSpeechCaptureDraft() {
    _syncSpeechCaptureDraftIntoNote(replace: true);
  }

  String _formatSpeechCaptureElapsed(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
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
    bool showFeedback = true,
  }) {
    final synced = _syncSourceTextIntoNoteDraft(
      text: text,
      replace: replace,
      emptyMessage: 'This source section does not contain readable text yet.',
    );
    if (!synced) {
      return;
    }

    final activeImportedPdf = _activeImportedPdf;
    final shouldAdoptTitle =
        activeImportedPdf != null &&
        _shouldAutoAdoptPdfTitle(activeImportedPdf.fileName);

    if (shouldAdoptTitle) {
      _applySystemTitle(_titleFromPdfName(activeImportedPdf.fileName));
    }

    if (showFeedback) {
      _showMessage(successMessage);
    }
  }

  Future<void> _applyImportedPdfToWorkspace(
    NotePdfImportResult imported, {
    required _ImportedPdfAction action,
  }) async {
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
        final openReader = await showNexusSuccessSheet(
          context: context,
          title: 'PDF source ready',
          message:
              '${imported.fileName} is linked in Sources. Review the reader when you are ready to move useful sections into Notes.',
          accent: softGold,
          iconAsset: NexusIcons.fileDocument,
          primaryLabel: 'Open reader',
          secondaryLabel: 'Stay here',
        );
        if (!mounted) return;
        if (openReader == true) {
          await _openSourceReader();
        }
        break;
      case _ImportedPdfAction.replace:
        _syncImportedPdfIntoNote(
          text: imported.extractedText,
          replace: true,
          successMessage: 'Full PDF extract moved into the note draft.',
          showFeedback: false,
        );
        await showNexusSuccessSheet(
          context: context,
          title: 'PDF moved into Notes',
          message:
              '${imported.fileName} replaced the note draft. Review the text before saving this workspace.',
          accent: noteLavender,
          iconAsset: NexusIcons.note,
          primaryLabel: 'Continue',
        );
        break;
      case _ImportedPdfAction.append:
        _syncImportedPdfIntoNote(
          text: imported.extractedText,
          replace: false,
          successMessage: 'Full PDF extract appended to the note draft.',
          showFeedback: false,
        );
        await showNexusSuccessSheet(
          context: context,
          title: 'PDF appended to Notes',
          message:
              '${imported.fileName} was added below the existing note content. Review the text before saving this workspace.',
          accent: noteLavender,
          iconAsset: NexusIcons.note,
          primaryLabel: 'Continue',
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

    final result = await Navigator.push<SourceReaderResult>(
      context,
      _buildWorkspaceRoute(
        SourceReaderScreen(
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
      case SourceReaderAction.append:
        _syncImportedPdfIntoNote(
          text: selectedPage.text,
          replace: false,
          successMessage: 'Current source page appended to the note draft.',
        );
        break;
      case SourceReaderAction.replace:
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
    return buildNexusWorkspaceRoute(child);
  }

  Future<void> _openGeneratedMap(MapModel map) async {
    await Navigator.push(
      context,
      _buildWorkspaceRoute(GeneratedMapScreen(map: map)),
    );
    if (!mounted) return;
    _reloadNoteOutputs();
  }

  Future<void> _openQuiz(QuizModel quiz) async {
    await Navigator.push(context, _buildWorkspaceRoute(QuizScreen(quiz: quiz)));
    if (!mounted) return;
    _reloadNoteOutputs();
  }

  Future<void> _openSlideDeck(SlideDeckModel deck) async {
    await Navigator.push(
      context,
      _buildWorkspaceRoute(
        SlideDeckScreen(
          deck: deck,
          repository: _slideDeckRepository,
          onRegenerate: () => _generateSlides(
            styleOverride: deck.style,
            showPreparationOverlay: false,
            showSuccessSheet: false,
            openAfterSuccess: false,
          ),
        ),
      ),
    );
    if (!mounted) return;
    _reloadNoteOutputs();
  }

  Future<bool> _saveNote({
    bool showFeedback = true,
    bool allowDuringGeneration = false,
  }) async {
    if (!allowDuringGeneration && _generationController.hasActiveJob) {
      _showMessage('Wait for the current generation to finish before saving.');
      return false;
    }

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
        _noteQuizzesFuture = _quizRepository.fetchQuizzesForNote(savedNote.id);
        _noteSlideDecksFuture = _slideDeckRepository.fetchDecksForNote(
          savedNote.id,
        );
        if (_isRefinedStudyHintDismissed) {
          _dismissedStudyHintNoteIds.add(savedNote.id);
        }
      });

      if (_isRefinedStudyHintDismissed) {
        unawaited(_persistDismissedStudyHintNoteIds());
      }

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
      unawaited(_loadAvailableTags());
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
    if (!_canStartGeneration()) return;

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

    _startMapGenerationJob(note);
  }

  void _startMapGenerationJob(NoteModel note) {
    void retryMap() => _startMapGenerationJob(note);

    _generationController.startJob(
      type: GenerationJobType.map,
      stage: GenerationJobStage.generating,
      title: 'Generating evidence map',
      message:
          'Paladia is reading this note and finding evidence-backed relationships.',
      originNoteId: note.id,
      onRetry: retryMap,
    );

    unawaited(() async {
      try {
        final generated = await _aiMapRepository.generateMapFromNote(note);
        _generationController.updateStage(
          stage: GenerationJobStage.savingOutput,
          title: 'Saving evidence map',
          message: 'The generated nodes and links are being saved to Studio.',
        );
        final createdMap = await _mapsRepository.createGeneratedMapFromNote(
          noteId: note.id,
          title: generated.mapTitle,
          nodes: generated.nodes,
          edges: generated.edges,
          provenance: generated.provenance,
        );
        final arrival = NoteEditorGeneratedArrival.map(createdMap);
        _generationController.complete(
          title: 'Evidence map ready',
          message: '${createdMap.title} is saved in this note\'s Studio tab.',
          onOpenOrigin: () => _openGeneratedArrival(note, arrival),
        );
        if (_isCurrentWorkspaceRoute) {
          await _showGeneratedMapSuccess(createdMap);
        }
      } on AppException catch (error) {
        _generationController.fail(
          title: 'Map generation paused',
          message: error.message,
          onRetry: retryMap,
        );
        if (mounted) {
          _showMessage(error.message);
          _showMapGenerationFailureNotice(error.message);
        }
      } catch (_) {
        const message = 'Failed to generate AI map.';
        _generationController.fail(
          title: 'Map generation paused',
          message: message,
          onRetry: retryMap,
        );
        if (mounted) {
          _showMessage(message);
          _showMapGenerationFailureNotice(message);
        }
      }
    }());
  }

  Future<void> _generateQuiz() async {
    if (!_canStartGeneration()) return;

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      _showMessage('Add a note title before generating a quiz.');
      return;
    }

    final saved = await _saveNote(showFeedback: false);
    if (!saved) return;

    final note = _currentNote;
    if (note == null) return;

    final activeImport = _activeImportedPdf;
    _startQuizGenerationJob(note: note, activeImport: activeImport);
  }

  void _startQuizGenerationJob({
    required NoteModel note,
    required NotePdfImportResult? activeImport,
  }) {
    void retryQuiz() {
      _startQuizGenerationJob(note: note, activeImport: activeImport);
    }

    _generationController.startJob(
      type: GenerationJobType.quiz,
      stage: GenerationJobStage.preparingSource,
      title: 'Preparing study source',
      message: 'Paladia is checking the saved note and PDF source for quiz generation.',
      originNoteId: note.id,
      onRetry: retryQuiz,
    );

    unawaited(() async {
      try {
        final sourceMaterial = await _quizSourceResolver.resolve(
          note: note,
          activeImport: activeImport,
          onProgress: (message) {
            _generationController.updateStage(
              stage: GenerationJobStage.preparingSource,
              title: 'Preparing study source',
              message: message,
            );
          },
        );

        if (!sourceMaterial.hasUsableSource) {
          throw const AppException(
            'Add a PDF source or write note content before generating a quiz.',
          );
        }

        _generationController.updateStage(
          stage: GenerationJobStage.generating,
          title: 'Generating practice quiz',
          message:
              'Paladia is creating source-backed questions and explanations.',
        );

        final generated = await _aiQuizRepository.generateQuizFromNote(
          note: note,
          pdfSourceText: sourceMaterial.pdfSourceText,
        );
        _generationController.updateStage(
          stage: GenerationJobStage.savingOutput,
          title: 'Saving practice quiz',
          message: 'The generated questions are being saved to Studio.',
        );
        final createdQuiz = await _quizRepository.createGeneratedQuizFromNote(
          noteId: note.id,
          quiz: generated,
        );
        final arrival = NoteEditorGeneratedArrival.quiz(createdQuiz);
        _generationController.complete(
          title: 'Practice quiz ready',
          message: '${createdQuiz.title} is saved in this note\'s Studio tab.',
          onOpenOrigin: () => _openGeneratedArrival(note, arrival),
        );
        if (_isCurrentWorkspaceRoute) {
          await _showGeneratedQuizSuccess(createdQuiz);
        }
      } on AppException catch (error) {
        _generationController.fail(
          title: 'Quiz generation paused',
          message: error.message,
          onRetry: retryQuiz,
        );
        if (mounted) {
          _showMessage(error.message);
          _showWorkspaceNotice(
            _WorkspaceNoticeState(
              icon: Icons.quiz_outlined,
              iconTint: Theme.of(context).colorScheme.error,
              title: 'Quiz generation paused',
              message: error.message,
              actionLabel: 'Retry',
              onAction: () {
                _dismissWorkspaceNotice();
                retryQuiz();
              },
            ),
          );
        }
      } catch (_) {
        const message = 'Failed to generate AI quiz.';
        _generationController.fail(
          title: 'Quiz generation paused',
          message: message,
          onRetry: retryQuiz,
        );
        if (mounted) {
          _showMessage(message);
          _showWorkspaceNotice(
            _WorkspaceNoticeState(
              icon: Icons.quiz_outlined,
              iconTint: Theme.of(context).colorScheme.error,
              title: 'Quiz generation paused',
              message: message,
              actionLabel: 'Retry',
              onAction: () {
                _dismissWorkspaceNotice();
                retryQuiz();
              },
            ),
          );
        }
      }
    }());
  }

  Future<SlideDeckModel?> _generateSlides({
    String? styleOverride,
    bool showPreparationOverlay = true,
    bool showSuccessSheet = true,
    bool openAfterSuccess = true,
  }) async {
    if (!_canStartGeneration()) return null;

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      _showMessage('Add a note title before generating slides.');
      return null;
    }

    final selectedStyle = styleOverride ?? await _promptSlideDeckStyle();
    if (!mounted || selectedStyle == null) {
      return null;
    }

    final saved = await _saveNote(showFeedback: false);
    if (!saved) return null;

    final note = _currentNote;
    if (note == null) return null;

    final activeImport = _activeImportedPdf;
    return _startSlidesGenerationJob(
      note: note,
      activeImport: activeImport,
      selectedStyle: selectedStyle,
      showPreparationOverlay: showPreparationOverlay,
      showSuccessSheet: showSuccessSheet,
      openAfterSuccess: openAfterSuccess,
    );
  }

  Future<SlideDeckModel?> _startSlidesGenerationJob({
    required NoteModel note,
    required NotePdfImportResult? activeImport,
    required String selectedStyle,
    required bool showPreparationOverlay,
    required bool showSuccessSheet,
    required bool openAfterSuccess,
  }) {
    final completer = Completer<SlideDeckModel?>();

    void retrySlides() {
      unawaited(
        _startSlidesGenerationJob(
          note: note,
          activeImport: activeImport,
          selectedStyle: selectedStyle,
          showPreparationOverlay: showPreparationOverlay,
          showSuccessSheet: showSuccessSheet,
          openAfterSuccess: openAfterSuccess,
        ),
      );
    }

    _generationController.startJob(
      type: GenerationJobType.slides,
      stage: GenerationJobStage.preparingSource,
      title: 'Preparing slide source',
      message:
          'Paladia is checking the saved note and PDF source for slide generation.',
      originNoteId: note.id,
      onRetry: retrySlides,
    );
    unawaited(() async {
      try {
        final sourceMaterial = await _slideSourceResolver.resolve(
          note: note,
          activeImport: activeImport,
          onProgress: showPreparationOverlay
              ? (message) {
                  _generationController.updateStage(
                    stage: GenerationJobStage.preparingSource,
                    title: 'Preparing slide source',
                    message: message,
                  );
                }
              : null,
        );

        if (!sourceMaterial.hasUsableSource) {
          throw const AppException(
            'Add a PDF source or write note content before generating slides.',
          );
        }

        _generationController.updateStage(
          stage: GenerationJobStage.generating,
          title: 'Generating revision slides',
          message: 'Paladia is creating a study deck from the selected source.',
        );
        final generated = await _aiSlidesRepository.generateSlidesFromNote(
          note: note,
          pdfSourceText: sourceMaterial.pdfSourceText,
          style: selectedStyle,
          includeEvidence: true,
        );
        _generationController.updateStage(
          stage: GenerationJobStage.savingOutput,
          title: 'Saving revision deck',
          message: 'The generated slides are being saved to Studio.',
        );
        final createdDeck = await _slideDeckRepository
            .createGeneratedSlideDeckFromNote(noteId: note.id, deck: generated);
        final arrival = NoteEditorGeneratedArrival.slides(createdDeck);
        _generationController.complete(
          title: 'Revision slides ready',
          message: '${createdDeck.title} is saved in this note\'s Studio tab.',
          onOpenOrigin: () => _openGeneratedArrival(note, arrival),
        );
        if (_isCurrentWorkspaceRoute) {
          if (showSuccessSheet) {
            await _showGeneratedSlidesSuccess(createdDeck);
          } else {
            _reloadNoteOutputs();
            _showMessage('Slides regenerated. Open the latest deck from Studio.');
          }
        }
        if (!completer.isCompleted) {
          completer.complete(createdDeck);
        }
      } on AppException catch (error) {
        _generationController.fail(
          title: 'Slide generation paused',
          message: error.message,
          onRetry: retrySlides,
        );
        if (mounted) {
          _showMessage(error.message);
          _showWorkspaceNotice(
            _WorkspaceNoticeState(
              icon: Icons.slideshow_outlined,
              iconTint: Theme.of(context).colorScheme.error,
              title: 'Slide generation paused',
              message: error.message,
              actionLabel: 'Retry',
              onAction: () {
                _dismissWorkspaceNotice();
                retrySlides();
              },
            ),
          );
        }
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      } catch (error) {
        final message = _unexpectedSlideFailureMessage(error);
        _generationController.fail(
          title: 'Slide generation paused',
          message: message,
          onRetry: retrySlides,
        );
        if (mounted) {
          _showMessage(message);
          _showWorkspaceNotice(
            _WorkspaceNoticeState(
              icon: Icons.slideshow_outlined,
              iconTint: Theme.of(context).colorScheme.error,
              title: 'Slide generation paused',
              message: message,
              actionLabel: 'Retry',
              onAction: () {
                _dismissWorkspaceNotice();
                retrySlides();
              },
            ),
          );
        }
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      }
    }());
    return completer.future;
  }

  Future<String?> _promptSlideDeckStyle() {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _SlideDeckStyleSheet(
          onSelected: (style) => Navigator.pop(sheetContext, style),
        );
      },
    );
  }

  void _switchTab(_NoteWorkspaceTab tab) {
    if (_currentTab == tab) return;
    _dismissKeyboard();
    setState(() {
      _currentTab = tab;
      _activeTagQuery = null;
    });
  }

  void _setReadMode(bool value) {
    _dismissKeyboard();
    setState(() {
      _isReadMode = value;
      _activeTagQuery = null;
    });
  }

  Future<void> _showNoteActions() async {
    _dismissKeyboard();

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final tokens = sheetContext.nexusTokens;
        Future<void> runAction(Future<void> Function() action) async {
          Navigator.pop(sheetContext);
          await action();
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surfaceStrong,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: tokens.border),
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
                            color: tokens.borderStrong,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textPrimary,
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
                        iconColor: danger,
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
        final tokens = dialogContext.nexusTokens;
        return NoteActionDialog(
          icon: Icons.edit_outlined,
          accentColor: primaryPurple,
          title: 'Rename note',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Title',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                autofocus: true,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Notebook title',
                  hintStyle: TextStyle(
                    color: tokens.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                  filled: true,
                  fillColor: tokens.surfaceTint,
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
                      color: tokens.border,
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
            NoteDialogButtonSpec(
              label: 'Cancel',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            NoteDialogButtonSpec(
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
      final notifyGenerationInBackground = _hasActiveGenerationJob;
      Navigator.pop(context);
      if (notifyGenerationInBackground) {
        _showGenerationBackgroundMessage();
      }
      return;
    }

    if (_isExitPromptOpen) {
      return;
    }

    _isExitPromptOpen = true;
    final generationRunning = _hasActiveGenerationJob;
    final action = await showDialog<_EditorExitAction>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.nexusTokens;
        return NoteActionDialog(
          icon: Icons.exit_to_app_rounded,
          accentColor: softGold,
          title: 'Leave this note?',
          content: Text(
            generationRunning
                ? 'Generation is still running. You can leave this screen, but unsaved edits cannot be saved until generation finishes.'
                : 'You have unsaved changes in this workspace. Save before leaving, or discard the draft changes.',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          actions: [
            NoteDialogButtonSpec(
              label: 'Cancel',
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.cancel),
            ),
            NoteDialogButtonSpec(
              label: generationRunning ? 'Leave without saving' : 'Discard',
              isDestructive: true,
              onPressed: () =>
                  Navigator.pop(dialogContext, _EditorExitAction.discard),
            ),
            if (!generationRunning)
              NoteDialogButtonSpec(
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
      final notifyGenerationInBackground = _hasActiveGenerationJob;
      Navigator.pop(context);
      if (notifyGenerationInBackground) {
        _showGenerationBackgroundMessage();
      }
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
            'Extracting text from the selected PDF.\nYou can close this status. Import will continue in the background.',
        allowCancel: true,
        cancelLabel: 'Run in background',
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
        'Import is continuing in the background. Review it here when it is ready.',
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

    await _applyImportedPdfToWorkspace(imported, action: action);
  }

  Future<void> _confirmDeleteNote() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.nexusTokens;
        return NoteActionDialog(
          icon: Icons.delete_outline_rounded,
          accentColor: danger,
          title: _hasSavedWorkspace ? 'Delete note?' : 'Discard draft?',
          content: Text(
            _hasSavedWorkspace
                ? 'This removes the note from My Notes and deletes generated maps created from it.'
                : 'This closes the draft and removes its unsaved text.',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          actions: [
            NoteDialogButtonSpec(
              label: 'Cancel',
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            NoteDialogButtonSpec(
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
            final tokens = context.nexusTokens;
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
              child: Container(
                decoration: BoxDecoration(
                  color: tokens.surfaceStrong,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: tokens.border),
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
                              color: tokens.borderStrong,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Translate',
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Current language: ${detection.label}${detection.isSupported ? '' : ' (unsupported)'}',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: tokens.surfaceTint,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Text(
                            'Creates a new copy. Your current note stays unchanged.',
                            style: TextStyle(
                              color: tokens.textSecondary,
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Chinese and English variants are best-effort.',
                          style: TextStyle(
                            color: tokens.textMuted,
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
                                        : tokens.surfaceTint,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: localSelection == option
                                          ? primaryPurple.withValues(
                                              alpha: 0.32,
                                            )
                                          : tokens.border,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          option.label,
                                          style: TextStyle(
                                            color: tokens.textPrimary,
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
                                            : tokens.textMuted,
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
                              foregroundColor: tokens.textInverse,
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

  String _slideStyleLabel(String style) {
    switch (style) {
      case 'dark_minimalist':
        return 'Dark deck';
      case 'neutral_simple':
        return 'Neutral deck';
      case 'clean_light':
      default:
        return 'Light deck';
    }
  }

  String _unexpectedSlideFailureMessage(Object error) {
    final details = _compactErrorDetails(error);
    if (details.isEmpty) {
      return 'Failed to generate AI slides.';
    }
    return 'Slides were generated, but Paladia could not save or reopen the deck. Details: $details';
  }

  String _compactErrorDetails(Object error) {
    final raw = error.toString().trim();
    if (raw.isEmpty) return '';
    final normalized = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceFirst('PostgrestException(message:', '')
        .replaceFirst('Exception:', '')
        .trim();
    const maxLength = 180;
    if (normalized.length <= maxLength) {
      return normalized;
    }
    return '${normalized.substring(0, maxLength).trim()}...';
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
    final tokens = context.nexusTokens;
    if (_isContentEmpty) {
      return Text(
        'This note is empty.',
        style: TextStyle(
          color: tokens.textSecondary,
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
              child: SelectableText.rich(
                TextSpan(children: _buildReadableNoteSpans(paragraph.trim())),
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 16.5,
                  height: 1.8,
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  List<TextSpan> _buildReadableNoteSpans(String text) {
    final tokens = context.nexusTokens;
    final segments = NoteReadTagSegments.parse(text);

    return segments
        .map(
          (segment) => TextSpan(
            text: segment.text,
            style: segment.isTag ? TextStyle(color: tokens.notes) : null,
          ),
        )
        .toList(growable: false);
  }

  Widget _buildSourcesTab() {
    final tokens = context.nexusTokens;
    final pendingBackgroundImport = _pendingBackgroundImportedPdf;
    final hasPendingBackgroundImport = pendingBackgroundImport != null;
    final hasNoteText = _wordCount > 0;
    final hasSpeechCaptureDraft = _speechCaptureState.hasTranscript;
    final sourceAccent = _hasImportedPdfSource || hasPendingBackgroundImport
        ? tokens.source
        : (hasSpeechCaptureDraft || _speechCaptureState.isListening
              ? tokens.brandAccent
              : tokens.notes);
    final sourceReady =
        hasPendingBackgroundImport ||
        _hasImportedPdfSource ||
        hasNoteText ||
        hasSpeechCaptureDraft;
    final notesReady = hasNoteText;
    final studioReady = _hasSavedWorkspace && hasNoteText;
    final activeWorkflowStep = studioReady
        ? 2
        : notesReady
        ? 1
        : 0;
    final sourceTitle = _hasImportedPdfSource
        ? _activePdfSourceLabel!
        : _displayTitle;
    final sourceDescription = hasPendingBackgroundImport
        ? 'A PDF finished processing. Choose how it should enter this notebook.'
        : (_hasImportedPdfSource
              ? 'Read the source here, then move only useful excerpts into Notes.'
              : 'Start from a text note or attach a PDF source.');
    final sourceStateLabel = hasPendingBackgroundImport
        ? 'Import ready'
        : (_isImportingPdf
              ? 'Importing'
              : (_hasStoredPdfSource
                    ? 'Source stored'
                    : (_hasImportedPdfSource
                          ? 'Source linked'
                          : (_hasSavedWorkspace ? 'Note saved' : 'New note'))));
    final attachedTitle = hasPendingBackgroundImport
        ? pendingBackgroundImport.fileName
        : (_hasImportedPdfSource ? _activePdfSourceLabel! : 'No PDF attached');
    final attachedSubtitle = hasPendingBackgroundImport
        ? 'Keep it as a source, append the extract, or replace empty draft text.'
        : (_hasImportedPdfSource
              ? (_hasStoredPdfSource
                    ? 'Stored source is ready to reopen in the reader.'
                    : 'Save once to make this source reopenable later.')
              : 'Import a PDF when your source material lives outside the note.');
    final primarySourceActionLabel = hasPendingBackgroundImport
        ? 'Review import'
        : (_hasImportedPdfSource && _hasLoadedImportedPdf
              ? 'Open Reader'
              : (_hasImportedPdfSource && _hasStoredPdfSource
                    ? 'Load Reader'
                    : (_hasImportedPdfSource
                          ? (_isImportingPdf
                                ? 'Importing PDF...'
                                : 'Re-import PDF')
                          : (_isImportingPdf
                                ? 'Importing PDF...'
                                : 'Import PDF'))));
    final primarySourceActionIcon = hasPendingBackgroundImport
        ? Icons.task_alt_rounded
        : (_hasImportedPdfSource
              ? Icons.menu_book_rounded
              : Icons.picture_as_pdf_outlined);
    final VoidCallback? primarySourceAction = hasPendingBackgroundImport
        ? _reviewPendingBackgroundImport
        : (_hasImportedPdfSource
              ? (_hasStoredPdfSource || _hasLoadedImportedPdf
                    ? _openSourceReader
                    : (_isImportingPdf ? null : _importPdfSource))
              : (_isImportingPdf ? null : _importPdfSource));
    final secondarySourceActionLabel = hasPendingBackgroundImport
        ? 'Import another'
        : (_hasImportedPdfSource ? 'Review Notes' : null);
    final VoidCallback? secondarySourceAction = hasPendingBackgroundImport
        ? (_isImportingPdf ? null : _importPdfSource)
        : (_hasImportedPdfSource
              ? () => _switchTab(_NoteWorkspaceTab.notes)
              : null);
    final tertiarySourceActionLabel =
        _hasImportedPdfSource && !hasPendingBackgroundImport
        ? (_isImportingPdf ? null : 'Replace PDF')
        : null;
    final VoidCallback? tertiarySourceAction =
        _hasImportedPdfSource && !hasPendingBackgroundImport
        ? (_isImportingPdf ? null : _importPdfSource)
        : null;

    return SingleChildScrollView(
      key: const ValueKey<String>('sources'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SourceStatusPanel(
            icon: _hasImportedPdfSource
                ? Icons.picture_as_pdf_outlined
                : Icons.description_outlined,
            iconTint: sourceAccent,
            stateLabel: sourceStateLabel,
            title: sourceTitle,
            description: sourceDescription,
          ),
          const SizedBox(height: 16),
          _SourceFilePanel(
            icon: hasPendingBackgroundImport
                ? Icons.download_done_rounded
                : _hasImportedPdfSource
                ? Icons.picture_as_pdf_outlined
                : Icons.upload_file_outlined,
            iconTint: tokens.source,
            title: attachedTitle,
            subtitle: attachedSubtitle,
            primaryLabel: primarySourceActionLabel,
            primaryIcon: primarySourceActionIcon,
            onPrimary: primarySourceAction,
            primaryIsLoading: _isImportingPdf && !hasPendingBackgroundImport,
            secondaryLabel: secondarySourceActionLabel,
            onSecondary: secondarySourceAction,
            tertiaryLabel: tertiarySourceActionLabel,
            tertiaryIcon: Icons.upload_file_outlined,
            onTertiary: tertiarySourceAction,
          ),
          const SizedBox(height: 16),
          _SpeechCapturePanel(
            state: _speechCaptureState,
            elapsedLabel: _formatSpeechCaptureElapsed(_speechCaptureElapsed),
            hasExistingNoteText: hasNoteText,
            onStart: _startSpeechCapture,
            onAppend: _appendSpeechCaptureDraft,
            onReplace: _replaceSpeechCaptureDraft,
            onClearDraft: _clearSpeechCaptureDraft,
          ),
          const SizedBox(height: 16),
          _SourcePreviewPanel(
            title: _hasLoadedImportedPdf && _selectedImportedPdfPage != null
                ? 'Preview from page ${_selectedImportedPdfPage!.number}'
                : 'Current source preview',
            body: _sourcePreview,
            emptyText:
                'No readable source preview is available yet. Import a PDF or write notes to create source material.',
            accent: sourceAccent,
          ),
          const SizedBox(height: 16),
          _SourceProgressRail(
            activeStepIndex: activeWorkflowStep,
            sourceReady: sourceReady,
            notesReady: notesReady,
            studioReady: studioReady,
          ),
          if (_hasImportedPdfSource &&
              !_hasLoadedImportedPdf &&
              !_hasStoredPdfSource) ...[
            const SizedBox(height: 12),
            _SourceNotice(
              icon: Icons.info_outline_rounded,
              accent: tokens.source,
              message:
                  'Save this workspace once to make the PDF reopenable later.',
            ),
          ],
          if (!isNotePdfImportSupportedPlatform()) ...[
            const SizedBox(height: 12),
            _SourceNotice(
              icon: Icons.phone_android_rounded,
              accent: tokens.textSecondary,
              message: 'PDF import is currently available on Android and iOS.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNotesTab() {
    final tokens = context.nexusTokens;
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
                color: tokens.surface,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: tokens.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: Theme.of(context).brightness == Brightness.dark
                          ? 0.14
                          : 0.08,
                    ),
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
                  AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => SizeTransition(
                      axisAlignment: -1,
                      sizeFactor: animation,
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: _shouldShowRefinedStudyHint
                        ? Padding(
                            key: const ValueKey<String>('refined-study-hint'),
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
                              decoration: BoxDecoration(
                                color: tokens.sourceSoft,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: tokens.source.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    _hasImportedPdfSource
                                        ? Icons.picture_as_pdf_outlined
                                        : Icons.lightbulb_outline_rounded,
                                    color: tokens.source,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      _hasImportedPdfSource
                                          ? (_isContentEmpty
                                                ? 'This note is still empty. Read the source in Sources, then move in only the pages or excerpts you want to refine here.'
                                                : 'This note is the refined study layer. Keep the full PDF in Sources, and use Notes for the parts you actually want to sharpen.')
                                          : 'Keep this note focused on the ideas you want to revisit. Add a source in Sources when you need the full document.',
                                      style: TextStyle(
                                        color: tokens.textSecondary,
                                        fontSize: 11.5,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  Semantics(
                                    button: true,
                                    label: 'Dismiss note guidance',
                                    child: IconButton(
                                      tooltip: 'Dismiss guidance',
                                      onPressed: _dismissRefinedStudyHint,
                                      visualDensity: VisualDensity.compact,
                                      style: IconButton.styleFrom(
                                        backgroundColor: tokens.source.withValues(
                                          alpha: 0.1,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                      ),
                                      constraints: const BoxConstraints(
                                        minWidth: 36,
                                        minHeight: 36,
                                      ),
                                      padding: const EdgeInsets.all(8),
                                      icon: Icon(
                                        Icons.close_rounded,
                                        color: tokens.source,
                                        size: 17,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox(
                            key: ValueKey<String>('refined-study-hint-hidden'),
                          ),
                  ),
                  if (_isReadMode) ...[
                    Text(
                      _displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: _hasImportedPdfSource ? 19 : 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: double.infinity,
                      height: 1,
                      color: tokens.border,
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
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Untitled notebook',
                        hintStyle: TextStyle(
                          color: tokens.textMuted,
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
                          color: tokens.textSecondary,
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Expanded(
                      child: TextField(
                        controller: _contentController,
                        focusNode: _contentFocusNode,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 15.5,
                          height: 1.62,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Write your note...',
                          hintStyle: TextStyle(
                            color: tokens.textMuted,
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
              color: tokens.textSecondary,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudioTab() {
    final tokens = context.nexusTokens;
    return FutureBuilder<List<MapModel>>(
      key: const ValueKey<String>('studio'),
      future: _noteMapsFuture,
      builder: (context, mapSnapshot) {
        return FutureBuilder<List<QuizModel>>(
          future: _noteQuizzesFuture,
          builder: (context, quizSnapshot) {
            return FutureBuilder<List<SlideDeckModel>>(
              future: _noteSlideDecksFuture,
              builder: (context, deckSnapshot) {
                final savedMaps = mapSnapshot.data ?? const <MapModel>[];
                final savedQuizzes = quizSnapshot.data ?? const <QuizModel>[];
                final savedDecks =
                    deckSnapshot.data ?? const <SlideDeckModel>[];
                final latestMap = savedMaps.isEmpty ? null : savedMaps.first;
                final latestQuiz = savedQuizzes.isEmpty
                    ? null
                    : savedQuizzes.first;
                final latestDeck = savedDecks.isEmpty ? null : savedDecks.first;
                final isLoadingOutputs =
                    mapSnapshot.connectionState == ConnectionState.waiting ||
                    quizSnapshot.connectionState == ConnectionState.waiting ||
                    deckSnapshot.connectionState == ConnectionState.waiting;
                final hasOutputError =
                    mapSnapshot.hasError ||
                    quizSnapshot.hasError ||
                    deckSnapshot.hasError;
                final hasSavedOutputs =
                    savedMaps.isNotEmpty ||
                    savedQuizzes.isNotEmpty ||
                    savedDecks.isNotEmpty;
                final generationRunning = _generationController.hasActiveJob;
                final generationStatusLabel = generationRunning
                    ? 'Generation running'
                    : 'Ready to Generate';

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_hasImportedPdfSource) ...[
                        _buildSectionLabel('Active Source'),
                        _InfoCard(
                          icon: Icons.picture_as_pdf_outlined,
                          iconTint: tokens.source,
                          title: _activePdfSourceLabel!,
                          subtitle:
                              'Quiz and Slides can use the stored PDF text directly. Node Map still uses the refined note text.',
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              const NoteMetaChip(label: 'PDF source'),
                              if (_latestImportedPdfPageCount != null)
                                NoteMetaChip(
                                  label:
                                      '${_latestImportedPdfPageCount!} pages',
                                ),
                              NoteMetaChip(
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
                          iconTint: tokens.source,
                          title: 'Node Map waits for refined note content',
                          subtitle:
                              'Quiz and Slides can use the saved PDF source. Move selected pages or excerpts into Notes when you want maps to follow your refined focus.',
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () =>
                                  _switchTab(_NoteWorkspaceTab.sources),
                              child: const Text('Open Sources'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],
                      _buildSectionLabel('Generate'),
                      _StudioActionCard(
                        icon: Icons.account_tree_rounded,
                        iconTint: tokens.studio,
                        title: 'Evidence Map',
                        subtitle:
                            'Map relationships from refined note text, then inspect node and connection evidence.',
                        statusLabel: !_hasSavedWorkspace
                            ? 'Save note first'
                            : _isContentEmpty
                            ? 'Add note content first'
                            : generationStatusLabel,
                        primaryActionLabel: latestMap == null
                            ? 'Build map'
                            : 'Regenerate',
                        onPrimaryAction:
                            !_hasSavedWorkspace ||
                                generationRunning ||
                                _isContentEmpty
                            ? null
                            : _generateNodeMap,
                        secondaryActionLabel: latestMap == null
                            ? null
                            : 'Inspect evidence',
                        onSecondaryAction: latestMap == null
                            ? null
                            : () => _openGeneratedMap(latestMap),
                        isBusy: false,
                      ),
                      const SizedBox(height: 14),
                      _StudioActionCard(
                        icon: Icons.quiz_outlined,
                        iconTint: tokens.notes,
                        title: 'Practice Quiz',
                        subtitle:
                            'Create answerable revision checks with explanations after each reveal.',
                        statusLabel: !_hasSavedWorkspace
                            ? 'Save note first'
                            : (!_hasImportedPdfSource && _isContentEmpty)
                            ? 'Add PDF or note text first'
                            : generationStatusLabel,
                        primaryActionLabel: latestQuiz == null
                            ? 'Generate Quiz'
                            : 'Regenerate',
                        onPrimaryAction:
                            !_hasSavedWorkspace ||
                                generationRunning ||
                                (!_hasImportedPdfSource && _isContentEmpty)
                            ? null
                            : _generateQuiz,
                        secondaryActionLabel: latestQuiz == null
                            ? null
                            : 'Open quiz',
                        onSecondaryAction: latestQuiz == null
                            ? null
                            : () => _openQuiz(latestQuiz),
                        isBusy: false,
                      ),
                      const SizedBox(height: 14),
                      _StudioActionCard(
                        icon: Icons.slideshow_outlined,
                        iconTint: tokens.source,
                        title: 'Revision Slides',
                        subtitle:
                            'Turn the PDF-first source into a 4-8 slide study deck with style and evidence options.',
                        statusLabel: !_hasSavedWorkspace
                            ? 'Save note first'
                            : (!_hasImportedPdfSource && _isContentEmpty)
                            ? 'Add PDF or note text first'
                            : generationStatusLabel,
                        primaryActionLabel: latestDeck == null
                            ? 'Create deck'
                            : 'Regenerate',
                        onPrimaryAction:
                            !_hasSavedWorkspace ||
                                generationRunning ||
                                (!_hasImportedPdfSource && _isContentEmpty)
                            ? null
                            : _generateSlides,
                        secondaryActionLabel: latestDeck == null
                            ? null
                            : 'Preview deck',
                        onSecondaryAction: latestDeck == null
                            ? null
                            : () => _openSlideDeck(latestDeck),
                        isBusy: false,
                      ),
                      const SizedBox(height: 22),
                      _buildSectionLabel('Saved Outputs'),
                      if (!_hasSavedWorkspace)
                        _InfoCard(
                          icon: Icons.lock_outline_rounded,
                          iconTint: tokens.textPrimary,
                          title: 'Studio unlocks after first save',
                          subtitle:
                              'Save the note once so outputs can stay linked to a stable workspace record.',
                          child: const SizedBox.shrink(),
                        )
                      else if (isLoadingOutputs)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: tokens.border),
                          ),
                          child: Column(
                            children: [
                              const NexusMorphLoader(
                                size: NexusLoaderSize.md,
                                color: primaryPurple,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Loading saved outputs...',
                                style: TextStyle(
                                  color: tokens.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (hasOutputError)
                        _InfoCard(
                          icon: Icons.error_outline_rounded,
                          iconTint: tokens.danger,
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
                      else if (!hasSavedOutputs)
                        _InfoCard(
                          icon: Icons.layers_clear_outlined,
                          iconTint: tokens.notes,
                          title: 'No outputs saved yet',
                          subtitle:
                              'Generate an evidence-backed node map, source quiz, or revision deck so outputs stay grounded on this note.',
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed:
                                  generationRunning ||
                                      (!_hasImportedPdfSource &&
                                          _isContentEmpty)
                                  ? null
                                  : _generateQuiz,
                              child: const Text('Generate Quiz'),
                            ),
                          ),
                        )
                      else
                        Column(
                          children: [
                            ...savedMaps.map(
                              (map) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _OutputCard(
                                  title: map.title,
                                  subtitle:
                                      '${_formatDate(map.updatedAt)} - Evidence-ready',
                                  tag: map.isPinned ? 'Pinned map' : 'Node map',
                                  icon: Icons.account_tree_rounded,
                                  accent: tokens.studio,
                                  onTap: () => _openGeneratedMap(map),
                                ),
                              ),
                            ),
                            ...savedQuizzes.map(
                              (quiz) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _OutputCard(
                                  title: quiz.title,
                                  subtitle:
                                      '${_formatDate(quiz.updatedAt)} - Source quiz ready',
                                  tag: 'Quiz',
                                  icon: Icons.quiz_outlined,
                                  accent: tokens.notes,
                                  onTap: () => _openQuiz(quiz),
                                ),
                              ),
                            ),
                            ...savedDecks.map(
                              (deck) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _OutputCard(
                                  title: deck.title,
                                  subtitle:
                                      '${_formatDate(deck.updatedAt)} - Revision deck ready',
                                  tag: _slideStyleLabel(deck.style),
                                  icon: Icons.slideshow_outlined,
                                  accent: tokens.source,
                                  onTap: () => _openSlideDeck(deck),
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildSectionLabel(String text) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          color: tokens.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final overlayStyle = AppTheme.systemOverlayStyleFor(
      context.nexusTokens,
      Theme.of(context).brightness,
    );
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final compactWritingChrome =
        keyboardOpen && _currentTab == _NoteWorkspaceTab.notes && !_isReadMode;
    final showTagSuggestions = keyboardOpen && _shouldShowTagSuggestions;
    final tagSuggestions = _tagSuggestionNames;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _attemptCloseEditor();
      },
      child: Scaffold(
        backgroundColor: tokens.canvas,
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
                                style: TextStyle(
                                  color: tokens.textPrimary,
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
                                    color: tokens.textSecondary,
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
                              : _hasActiveGenerationJob
                              ? () => _showMessage(
                                  'Wait for generation to finish before saving edits.',
                                )
                              : () => _saveNote(),
                          style: TextButton.styleFrom(
                            backgroundColor: _hasUnsavedChanges
                                ? tokens.notesSoft
                                : tokens.surfaceTint,
                            foregroundColor: _hasUnsavedChanges
                                ? tokens.notes
                              : tokens.textSecondary,
                            disabledBackgroundColor: tokens.surfaceTint,
                            disabledForegroundColor: tokens.textSecondary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _isSaving
                              ? const NexusMorphLoader(
                                  size: NexusLoaderSize.sm,
                                  color: primaryPurple,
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
                      child: NoteContextMetaRow(labels: _topMetaLabels()),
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
              if (showTagSuggestions)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: keyboardOpen ? 16 : 104,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextFieldTapRegion(
                      child: _TagSuggestionStrip(
                        suggestions: tagSuggestions,
                        onSelected: _applyTagSuggestion,
                      ),
                    ),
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
                color: tokens.surfaceStrong,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: tokens.border),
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
                      accent: tokens.source,
                      isSelected: _currentTab == _NoteWorkspaceTab.sources,
                      onTap: () => _switchTab(_NoteWorkspaceTab.sources),
                    ),
                  ),
                  Expanded(
                    child: _TabButton(
                      icon: Icons.edit_note_rounded,
                      label: 'Notes',
                      accent: tokens.notes,
                      isSelected: _currentTab == _NoteWorkspaceTab.notes,
                      onTap: () => _switchTab(_NoteWorkspaceTab.notes),
                    ),
                  ),
                  Expanded(
                    child: _TabButton(
                      icon: Icons.auto_awesome_outlined,
                      label: 'Studio',
                      accent: tokens.studio,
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
    ));
  }
}

class _TagSuggestionStrip extends StatelessWidget {
  const _TagSuggestionStrip({
    required this.suggestions,
    required this.onSelected,
  });

  final List<String> suggestions;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxTrayWidth = math.min(screenWidth - 48, 440.0);
    final suggestionWidgets = suggestions.isEmpty
        ? const <Widget>[_TagSuggestionEmptyPill()]
        : suggestions
              .map(
                (tagName) => _TagSuggestionPill(
                  tagName: tagName,
                  onSelected: onSelected,
                ),
              )
              .toList(growable: false);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxTrayWidth),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
        decoration: BoxDecoration(
          color: tokens.surfaceStrong,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _NoteEditorScreenState.noteLavender.withValues(alpha: 0.22),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 16,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _NoteEditorScreenState.noteLavender.withValues(
                  alpha: 0.12,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _NoteEditorScreenState.noteLavender.withValues(
                    alpha: 0.12,
                  ),
                ),
              ),
              child: const Icon(
                Icons.sell_outlined,
                color: _NoteEditorScreenState.noteLavender,
                size: 17,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (
                      var index = 0;
                      index < suggestionWidgets.length;
                      index++
                    ) ...[
                      if (index > 0) const SizedBox(width: 6),
                      suggestionWidgets[index],
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagSuggestionPill extends StatelessWidget {
  const _TagSuggestionPill({required this.tagName, required this.onSelected});

  final String tagName;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 220),
      child: Semantics(
        button: true,
        label: 'Insert tag $tagName',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onSelected(tagName),
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: tokens.surfaceTint,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _NoteEditorScreenState.noteLavender.withValues(
                  alpha: 0.2,
                ),
              ),
            ),
            child: Center(
              widthFactor: 1,
              child: Text(
                tagName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _NoteEditorScreenState.noteLavender,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TagSuggestionEmptyPill extends StatelessWidget {
  const _TagSuggestionEmptyPill();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: tokens.border,
        ),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          'No match found',
          style: TextStyle(
            color: tokens.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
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
    final tokens = context.nexusTokens;
    return IconButton(
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: tokens.surfaceTint,
        foregroundColor: tokens.textPrimary,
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
    final tokens = context.nexusTokens;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.border),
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
    final tokens = context.nexusTokens;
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
                    ? tokens.notes
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: isSelected
                      ? tokens.textInverse
                      : tokens.textSecondary,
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
    final tokens = context.nexusTokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.border),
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
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: tokens.textSecondary,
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
    final tokens = context.nexusTokens;
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: tokens.surfaceStrong,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: tokens.border),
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
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        notice.message,
                        style: TextStyle(
                          color: tokens.textSecondary,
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
                    foregroundColor: tokens.textSecondary,
                    backgroundColor: tokens.surfaceTint,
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
                    backgroundColor: tokens.notes,
                    foregroundColor: tokens.textInverse,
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

class _ImportedPdfActionSheet extends StatelessWidget {
  const _ImportedPdfActionSheet({
    required this.imported,
    required this.hasExistingNoteText,
    required this.onSelected,
  });

  final NotePdfImportResult imported;
  final bool hasExistingNoteText;
  final ValueChanged<_ImportedPdfAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          decoration: BoxDecoration(
            color: tokens.surfaceStrong,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: tokens.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.34),
                blurRadius: 24,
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
                  width: 52,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: tokens.borderStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _NoteEditorScreenState.softGold.withValues(
                        alpha: 0.14,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _NoteEditorScreenState.softGold.withValues(
                          alpha: 0.28,
                        ),
                      ),
                    ),
                    child: Icon(
                      Icons.picture_as_pdf_outlined,
                      color: _NoteEditorScreenState.softGold,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Import ready',
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            height: 1.12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Choose how this PDF enters the notebook.',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: tokens.surfaceTint,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      imported.fileName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        NoteMetaChip(label: '${imported.pageCount} pages'),
                        NoteMetaChip(
                          label: '${imported.wordCount} extracted words',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _ImportedPdfChoiceTile(
                icon: Icons.folder_open_outlined,
                title: 'Keep as source',
                subtitle:
                    'Recommended. Save the PDF for reading, then move only useful parts into Notes.',
                accent: _NoteEditorScreenState.softGold,
                isRecommended: true,
                onTap: () => onSelected(_ImportedPdfAction.sourceOnly),
              ),
              const SizedBox(height: 10),
              _ImportedPdfChoiceTile(
                icon: Icons.post_add_rounded,
                title: 'Append extract to Notes',
                subtitle:
                    'Add the full extracted text below your current note content.',
                accent: _NoteEditorScreenState.noteLavender,
                onTap: () => onSelected(_ImportedPdfAction.append),
              ),
              const SizedBox(height: 10),
              _ImportedPdfChoiceTile(
                icon: Icons.warning_amber_rounded,
                title: hasExistingNoteText
                    ? 'Replace current Notes'
                    : 'Use as Notes',
                subtitle: hasExistingNoteText
                    ? 'Replaces the existing note text with the PDF extract.'
                    : 'Copies the PDF extract into the empty note body.',
                accent: _NoteEditorScreenState.accentMagenta,
                onTap: () => onSelected(_ImportedPdfAction.replace),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportedPdfChoiceTile extends StatelessWidget {
  const _ImportedPdfChoiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
    this.isRecommended = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;
  final bool isRecommended;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isRecommended ? 0.16 : 0.08),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: accent.withValues(alpha: isRecommended ? 0.34 : 0.18),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (isRecommended)
                          _SourceStateBadge(
                            label: 'Recommended',
                            accent: accent,
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpeechTranscriptActionGrid extends StatelessWidget {
  const _SpeechTranscriptActionGrid({
    required this.hasExistingNoteText,
    required this.onAppend,
    required this.onReplace,
    required this.onDiscard,
  });

  final bool hasExistingNoteText;
  final VoidCallback onAppend;
  final VoidCallback onReplace;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ImportedPdfChoiceTile(
          icon: Icons.playlist_add_rounded,
          title: 'Append to Notes',
          subtitle: 'Add this transcript below the current note draft.',
          accent: _NoteEditorScreenState.noteLavender,
          isRecommended: true,
          onTap: onAppend,
        ),
        const SizedBox(height: 10),
        _ImportedPdfChoiceTile(
          icon: Icons.swap_horiz_rounded,
          title: hasExistingNoteText ? 'Replace current Notes' : 'Use as Notes',
          subtitle: hasExistingNoteText
              ? 'Replace the current note draft with this transcript.'
              : 'Move this transcript into the empty note draft.',
          accent: _NoteEditorScreenState.accentMagenta,
          onTap: onReplace,
        ),
        const SizedBox(height: 10),
        _ImportedPdfChoiceTile(
          icon: Icons.delete_outline_rounded,
          title: 'Discard transcript',
          subtitle: 'Remove this temporary speech draft from Sources.',
          accent: _NoteEditorScreenState.danger,
          onTap: onDiscard,
        ),
      ],
    );
  }
}

class _SourceStatusPanel extends StatelessWidget {
  const _SourceStatusPanel({
    required this.icon,
    required this.iconTint,
    required this.stateLabel,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color iconTint;
  final String stateLabel;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          iconTint.withValues(alpha: 0.035),
          tokens.surface,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: iconTint.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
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
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconTint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: iconTint.withValues(alpha: 0.22)),
                ),
                child: Icon(icon, color: iconTint, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              height: 1.16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _SourceStateBadge(label: stateLabel, accent: iconTint),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      description,
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SourceFilePanel extends StatelessWidget {
  const _SourceFilePanel({
    required this.icon,
    required this.iconTint,
    required this.title,
    required this.subtitle,
    required this.primaryLabel,
    required this.primaryIcon,
    required this.onPrimary,
    this.primaryIsLoading = false,
    this.secondaryLabel,
    this.onSecondary,
    this.tertiaryLabel,
    this.tertiaryIcon,
    this.onTertiary,
  });

  final IconData icon;
  final Color iconTint;
  final String title;
  final String subtitle;
  final String primaryLabel;
  final IconData primaryIcon;
  final VoidCallback? onPrimary;
  final bool primaryIsLoading;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final String? tertiaryLabel;
  final IconData? tertiaryIcon;
  final VoidCallback? onTertiary;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final secondaryAccent = secondaryLabel == 'Review Notes'
        ? tokens.notes
        : tokens.textSecondary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          iconTint.withValues(alpha: 0.045),
          tokens.surfaceStrong,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: iconTint.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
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
                      'Source file',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              ElevatedButton.icon(
                onPressed: onPrimary,
                style: ElevatedButton.styleFrom(
                  backgroundColor: iconTint,
                  foregroundColor: tokens.textInverse,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: primaryIsLoading
                    ? NexusBoxLoader(
                        size: NexusLoaderSize.sm,
                        color: tokens.textInverse,
                      )
                    : Icon(primaryIcon, size: 18),
                label: Text(
                  primaryLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (secondaryLabel != null)
                OutlinedButton(
                  onPressed: onSecondary,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: secondaryAccent,
                    minimumSize: const Size(0, 48),
                    side: BorderSide(
                      color: secondaryAccent.withValues(alpha: 0.22),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    secondaryLabel!,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              if (tertiaryLabel != null)
                OutlinedButton.icon(
                  onPressed: onTertiary,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.source,
                    minimumSize: const Size(0, 48),
                    side: BorderSide(
                      color: tokens.source.withValues(
                        alpha: 0.24,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: Icon(
                    tertiaryIcon ?? Icons.upload_file_outlined,
                    size: 18,
                  ),
                  label: Text(
                    tertiaryLabel!,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpeechCapturePanel extends StatelessWidget {
  const _SpeechCapturePanel({
    required this.state,
    required this.elapsedLabel,
    required this.hasExistingNoteText,
    required this.onStart,
    required this.onAppend,
    required this.onReplace,
    required this.onClearDraft,
  });

  final SpeechCaptureState state;
  final String elapsedLabel;
  final bool hasExistingNoteText;
  final Future<void> Function() onStart;
  final VoidCallback onAppend;
  final VoidCallback onReplace;
  final VoidCallback onClearDraft;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final isListening = state.status == SpeechCaptureStatus.listening;
    final isPreparing = state.status == SpeechCaptureStatus.initializing;
    final isStopping = state.status == SpeechCaptureStatus.stopping;
    final hasDraft = state.hasTranscript;
    final hasError =
        state.status == SpeechCaptureStatus.error ||
        state.status == SpeechCaptureStatus.unavailable;
    final isBusy = isPreparing || isStopping;
    final accent = hasError
        ? tokens.danger
        : tokens.brandAccent;
    final statusLabel = isListening
        ? 'Listening'
        : isPreparing
        ? 'Preparing'
        : isStopping
        ? 'Stopping'
        : hasDraft
        ? 'Draft ready'
        : hasError
        ? 'Unavailable'
        : 'Ready';
    final helperText = hasError
        ? state.errorMessage ?? 'Speech recognition could not start.'
        : isListening
        ? 'Speak a short study note. The waveform reacts to your voice.'
        : hasDraft
        ? 'Temporary transcript draft is ready. Open the recorder to review or replace it.'
        : 'Open a focused recorder with a full transcript area and live waveform.';
    final primaryLabel = isPreparing
        ? 'Preparing...'
        : isStopping
        ? 'Stopping...'
        : 'Open recorder';
    final primaryIcon = hasDraft
        ? Icons.mic_external_on_rounded
        : Icons.mic_rounded;
    final primaryAction = isBusy ? null : () => unawaited(onStart());
    final transcript = state.transcript.trim();

    return Semantics(
      container: true,
      liveRegion: true,
      label: 'Live speech capture. $statusLabel.',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            accent.withValues(alpha: isListening ? 0.075 : 0.045),
            tokens.surfaceStrong,
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: accent.withValues(alpha: 0.2)),
          boxShadow: [
            if (isListening)
              BoxShadow(
                color: accent.withValues(alpha: 0.12),
                blurRadius: 22,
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
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accent.withValues(alpha: 0.2)),
                  ),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    color: accent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Live speech capture',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _SourceStateBadge(label: statusLabel, accent: accent),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        helperText,
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 12.5,
                          height: 1.38,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              height: 74,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: tokens.surfaceTint,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: tokens.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      elapsedLabel,
                      style: TextStyle(
                        color: isListening
                            ? tokens.textPrimary
                            : tokens.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SpeechWaveform(
                      soundLevel: state.soundLevel,
                      isListening: isListening,
                      hasTranscript: hasDraft,
                      accent: accent,
                    ),
                  ),
                ],
              ),
            ),
            if (transcript.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: tokens.surfaceTint,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: tokens.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Transcript draft',
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      transcript,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 13.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (hasDraft) ...[
              const SizedBox(height: 14),
              _SpeechTranscriptActionGrid(
                hasExistingNoteText: hasExistingNoteText,
                onAppend: onAppend,
                onReplace: onReplace,
                onDiscard: onClearDraft,
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: primaryAction,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: tokens.textInverse,
                    disabledBackgroundColor: tokens.surfaceTint,
                    disabledForegroundColor: tokens.textSecondary,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  icon: isBusy
                      ? NexusMorphLoader(
                          size: NexusLoaderSize.sm,
                          color: tokens.textInverse,
                        )
                      : Icon(primaryIcon, size: 18),
                  label: Text(
                    primaryLabel,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeechWaveform extends StatefulWidget {
  const _SpeechWaveform({
    required this.soundLevel,
    required this.isListening,
    required this.hasTranscript,
    required this.accent,
  });

  final double soundLevel;
  final bool isListening;
  final bool hasTranscript;
  final Color accent;

  @override
  State<_SpeechWaveform> createState() => _SpeechWaveformState();
}

class _SpeechWaveformState extends State<_SpeechWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _SpeechWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _syncAnimation() {
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (widget.isListening && !disableAnimations) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Semantics(
      label: widget.isListening
          ? 'Voice waveform reacting to microphone input.'
          : 'Voice waveform idle.',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _SpeechWaveformPainter(
              soundLevel: widget.soundLevel,
              isListening: widget.isListening,
              hasTranscript: widget.hasTranscript,
              accent: widget.accent,
              baseline: tokens.textMuted,
              baseBarColor: tokens.textPrimary,
              phase: _controller.value,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _SpeechWaveformPainter extends CustomPainter {
  const _SpeechWaveformPainter({
    required this.soundLevel,
    required this.isListening,
    required this.hasTranscript,
    required this.accent,
    required this.baseline,
    required this.baseBarColor,
    required this.phase,
  });

  final double soundLevel;
  final bool isListening;
  final bool hasTranscript;
  final Color accent;
  final Color baseline;
  final Color baseBarColor;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    const barCount = 38;
    final centerY = size.height / 2;
    final widthStep = size.width / barCount;
    final normalizedLevel = ((soundLevel + 2) / 12).clamp(0.0, 1.0).toDouble();
    final intensity = isListening
        ? math.max(0.18, normalizedLevel)
        : hasTranscript
        ? 0.3
        : 0.08;
    final paint = Paint()
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;
    final baselinePaint = Paint()
      ..color = baseline.withValues(alpha: 0.42)
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;

    for (var index = 0; index < barCount; index++) {
      final x = widthStep * index + widthStep / 2;
      if (index.isEven) {
        canvas.drawLine(
          Offset(x, centerY),
          Offset(x + widthStep * 0.18, centerY),
          baselinePaint,
        );
      }

      final distanceFromCenter =
          (index - (barCount - 1) / 2).abs() / ((barCount - 1) / 2);
      final envelope = 1 - distanceFromCenter * 0.55;
      final pulse = math.sin(index * 0.72 + phase * math.pi * 2);
      final secondaryPulse = math.cos(index * 0.37 + phase * math.pi * 3);
      final motion = isListening
          ? 0.62 + pulse.abs() * 0.28 + secondaryPulse.abs() * 0.1
          : 0.72;
      final height = 6 + (size.height - 12) * envelope * intensity * motion;
      final opacity = isListening
          ? 0.48 + envelope * 0.42
          : hasTranscript
          ? 0.34 + envelope * 0.28
          : 0.22;

      paint.color = Color.lerp(
        baseBarColor,
        accent,
        isListening ? 0.36 + envelope * 0.38 : 0.16,
      )!.withValues(alpha: opacity);
      canvas.drawLine(
        Offset(x, centerY - height / 2),
        Offset(x, centerY + height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpeechWaveformPainter oldDelegate) {
    return soundLevel != oldDelegate.soundLevel ||
        isListening != oldDelegate.isListening ||
        hasTranscript != oldDelegate.hasTranscript ||
        accent != oldDelegate.accent ||
        baseline != oldDelegate.baseline ||
        baseBarColor != oldDelegate.baseBarColor ||
        phase != oldDelegate.phase;
  }
}

class _SourcePreviewPanel extends StatelessWidget {
  const _SourcePreviewPanel({
    required this.title,
    required this.body,
    required this.emptyText,
    required this.accent,
  });

  final String title;
  final String body;
  final String emptyText;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final preview = body.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            preview.isEmpty ? emptyText : preview,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: preview.isEmpty
                  ? tokens.textSecondary
                  : tokens.textPrimary,
              fontSize: 14,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceProgressRail extends StatelessWidget {
  const _SourceProgressRail({
    required this.activeStepIndex,
    required this.sourceReady,
    required this.notesReady,
    required this.studioReady,
  });

  final int activeStepIndex;
  final bool sourceReady;
  final bool notesReady;
  final bool studioReady;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final sourceDetail = sourceReady ? 'Ready' : 'Add source';
    final notesDetail = notesReady ? 'Has notes' : 'Refine next';
    final studioDetail = studioReady ? 'Ready' : 'Save first';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SourceRailStep(
              label: 'Sources',
              detail: sourceDetail,
              icon: Icons.folder_open_outlined,
              accent: tokens.source,
              isActive: activeStepIndex == 0,
              isComplete: sourceReady,
            ),
          ),
          _SourceRailDivider(
            isComplete: notesReady,
            accent: tokens.notes,
          ),
          Expanded(
            child: _SourceRailStep(
              label: 'Notes',
              detail: notesDetail,
              icon: Icons.edit_note_rounded,
              accent: tokens.notes,
              isActive: activeStepIndex == 1,
              isComplete: notesReady,
            ),
          ),
          _SourceRailDivider(
            isComplete: studioReady,
            accent: tokens.studio,
          ),
          Expanded(
            child: _SourceRailStep(
              label: 'Studio',
              detail: studioDetail,
              icon: Icons.auto_awesome_rounded,
              accent: tokens.studio,
              isActive: activeStepIndex == 2,
              isComplete: studioReady,
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceRailStep extends StatelessWidget {
  const _SourceRailStep({
    required this.label,
    required this.detail,
    required this.icon,
    required this.accent,
    this.isActive = false,
    this.isComplete = false,
  });

  final String label;
  final String detail;
  final IconData icon;
  final Color accent;
  final bool isActive;
  final bool isComplete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final stateAccent = isActive || isComplete
        ? accent
        : tokens.textSecondary;
    final iconData = isComplete && !isActive ? Icons.check_rounded : icon;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: stateAccent.withValues(alpha: isActive ? 0.16 : 0.07),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: stateAccent.withValues(alpha: 0.18)),
          ),
          child: Icon(iconData, color: stateAccent, size: 18),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: isActive ? tokens.textPrimary : tokens.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: tokens.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SourceRailDivider extends StatelessWidget {
  const _SourceRailDivider({required this.isComplete, required this.accent});

  final bool isComplete;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      width: 18,
      height: 1,
      margin: const EdgeInsets.only(bottom: 28),
      color: isComplete ? accent.withValues(alpha: 0.52) : tokens.border,
    );
  }
}

class _SourceNotice extends StatelessWidget {
  const _SourceNotice({
    required this.icon,
    required this.accent,
    required this.message,
  });

  final IconData icon;
  final Color accent;
  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.14)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceStateBadge extends StatelessWidget {
  const _SourceStateBadge({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: accent,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SlideDeckStyleSheet extends StatelessWidget {
  const _SlideDeckStyleSheet({required this.onSelected});

  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          decoration: BoxDecoration(
            color: tokens.surfaceStrong,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: tokens.borderStrong,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Text(
                'Choose slide style',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'The deck content stays academic and source-grounded. Style only affects the preview/export direction.',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              _SheetActionTile(
                icon: Icons.light_mode_outlined,
                title: 'Clean light',
                subtitle: 'White academic deck with restrained accents.',
                iconColor: _NoteEditorScreenState.softGold,
                onTap: () => onSelected('clean_light'),
              ),
              _SheetActionTile(
                icon: Icons.dark_mode_outlined,
                title: 'Dark minimalist',
                subtitle: 'Dark revision deck for focused study preview.',
                iconColor: _NoteEditorScreenState.accentMagenta,
                onTap: () => onSelected('dark_minimalist'),
              ),
              _SheetActionTile(
                icon: Icons.tune_outlined,
                title: 'Neutral simple',
                subtitle: 'Muted low-distraction deck for broad topics.',
                iconColor: _NoteEditorScreenState.primaryPurple,
                onTap: () => onSelected('neutral_simple'),
              ),
            ],
          ),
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
    final tokens = context.nexusTokens;
    final hasActions =
        primaryActionLabel != null || secondaryActionLabel != null;
    final primaryForeground = tokens.textInverse;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: tokens.border),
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
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: tokens.textSecondary,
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
          NoteMetaChip(label: statusLabel),
          if (hasActions) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (primaryActionLabel != null)
                  Expanded(
                    child: ElevatedButton(
                      onPressed: onPrimaryAction,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: iconTint,
                        foregroundColor: primaryForeground,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: isBusy
                          ? NexusMorphLoader(
                              size: NexusLoaderSize.sm,
                              color: primaryForeground,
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
                        foregroundColor: tokens.textPrimary,
                        side: BorderSide(color: tokens.border),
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
    required this.accent,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String tag;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: tokens.border),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: accent, size: 22),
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
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: tokens.textSecondary,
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
                  NoteMetaChip(label: tag),
                  const SizedBox(height: 10),
              Icon(
                Icons.chevron_right_rounded,
                color: tokens.textSecondary,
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
    final tokens = context.nexusTokens;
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
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: tokens.textMuted,
                ),
              ],
            ),
          ),
        ),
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
    final tokens = context.nexusTokens;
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
          color: tokens.surfaceStrong,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: tokens.border),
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
            const NexusMorphLoader(
              size: NexusLoaderSize.md,
              color: _NoteEditorScreenState.primaryPurple,
            ),
            const SizedBox(height: 16),
            Text(
              state.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.textPrimary,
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
                  color: tokens.textSecondary,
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
                  color: tokens.textPrimary,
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
                  color: tokens.textMuted,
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
                  backgroundColor: tokens.surfaceTint,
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

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? accent.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected
                  ? accent.withValues(alpha: 0.24)
                  : Colors.transparent,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: isSelected ? accent : tokens.textSecondary,
                size: 18,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  color: isSelected
                      ? tokens.textPrimary
                      : tokens.textSecondary,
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
