import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/notes/data/note_directory_data.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';
import 'package:nexus/features/notes/presentation/note_directory_state.dart';
import 'package:nexus/features/notes/presentation/note_editor_screen.dart';
import 'package:nexus/features/tags/data/tag_color.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/archive_undo_notice.dart';
import 'package:nexus/shared/widgets/loading_view.dart';
import 'package:nexus/shared/widgets/nexus_icon.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';

class NotesDirectoryScreen extends StatefulWidget {
  const NotesDirectoryScreen({super.key});

  @override
  State<NotesDirectoryScreen> createState() => _NotesDirectoryScreenState();
}

class _NotesDirectoryScreenState extends State<NotesDirectoryScreen> {
  final _notesRepository = const NotesRepository();
  final _pinUpdateIds = <String>{};
  late Future<NoteDirectoryData> _directoryFuture;

  NoteDirectoryData? _directoryData;
  NoteDirectorySortField _sortField = NoteDirectorySortField.lastEdited;
  NoteDirectorySortDirection _sortDirection =
      NoteDirectorySortDirection.descending;
  NoteDirectoryFilters _filters = const NoteDirectoryFilters();
  var _isRefreshing = false;
  String? _openSwipeNoteId;

  @override
  void initState() {
    super.initState();
    _directoryFuture = _startDirectoryLoad();
  }

  Future<NoteDirectoryData> _startDirectoryLoad() {
    final future = _notesRepository.fetchDirectoryData();
    future
        .then((data) {
          if (!mounted || !identical(_directoryFuture, future)) return;
          setState(() {
            _directoryData = data;
          });
        })
        .catchError((Object _) {});
    return future;
  }

  Future<void> _refreshDirectory() async {
    late Future<NoteDirectoryData> future;
    setState(() {
      future = _startDirectoryLoad();
      _directoryFuture = future;
    });
    await future;
  }

  void _reloadDirectory() {
    _refreshDirectory();
  }

  void _setOpenSwipeNote(String? noteId) {
    if (_openSwipeNoteId == noteId) return;
    setState(() => _openSwipeNoteId = noteId);
  }

  Future<void> _openEditor({NoteModel? note}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => NoteEditorScreen(note: note)),
    );
    if (mounted) {
      await _refreshDirectory();
    }
  }

  void _selectSort(NoteDirectorySortField sortField) {
    final state = _currentState();
    final nextState = state.selectSortField(sortField);
    setState(() {
      _sortField = nextState.sortField;
      _sortDirection = nextState.sortDirection;
    });
  }

  Future<void> _showFilters(NoteDirectoryState state) async {
    final nextFilters = await showModalBottomSheet<NoteDirectoryFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          _DirectoryFilterSheet(initialFilters: state.filters, state: state),
    );

    if (nextFilters == null || !mounted) return;
    setState(() {
      _filters = nextFilters;
    });
  }

  Future<void> _togglePinned(NoteDirectoryEntry entry) async {
    final noteId = entry.note.id;
    if (_pinUpdateIds.contains(noteId)) return;

    final previousData = _directoryData;
    if (previousData == null) return;
    final nextPinned = !entry.note.isPinned;
    final optimisticData = previousData.copyWith(
      notes: previousData.notes
          .map(
            (note) =>
                note.id == noteId ? note.copyWith(isPinned: nextPinned) : note,
          )
          .toList(growable: false),
    );

    setState(() {
      _pinUpdateIds.add(noteId);
      _directoryData = optimisticData;
    });

    try {
      await _notesRepository.setPinned(noteId: noteId, isPinned: nextPinned);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _directoryData = previousData;
      });
      _showMessage('Could not update the pin. Please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _pinUpdateIds.remove(noteId);
        });
      }
    }
  }

  Future<void> _archiveNote(NoteDirectoryEntry entry) async {
    try {
      await _notesRepository.archiveNote(entry.note.id);
    } catch (_) {
      if (mounted) {
        _showMessage('Could not archive the note. Please try again.');
      }
      return;
    }

    if (!mounted) return;
    final data = _directoryData;
    if (data == null) return;
    setState(() {
      _directoryData = data.copyWith(
        notes: data.notes
            .where((note) => note.id != entry.note.id)
            .toList(growable: false),
      );
    });
    _showArchiveUndo(entry);
  }

  void _showArchiveUndo(NoteDirectoryEntry entry) {
    final title = entry.note.title.trim().isEmpty
        ? 'Note'
        : entry.note.title.trim();
    showArchiveUndoNotice(
      context,
      message: '“$title” moved to Archive.',
      onUndo: () async {
        try {
          await _notesRepository.restoreNote(entry.note.id);
          if (mounted) {
            await _refreshDirectory();
          }
        } catch (_) {
          if (mounted) {
            _showMessage('Could not restore the note. Please try again.');
          }
        }
      },
    );
  }

  void _setRefreshStatus(RefreshIndicatorStatus? status) {
    final isRefreshing = status == RefreshIndicatorStatus.refresh;
    if (!mounted || _isRefreshing == isRefreshing) return;
    setState(() => _isRefreshing = isRefreshing);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  NoteDirectoryState _currentState([NoteDirectoryData? fallbackData]) {
    final data = _directoryData ?? fallbackData;
    return NoteDirectoryState(
      snapshot: NoteDirectorySnapshot.fromDirectoryData(
        data ??
            const NoteDirectoryData(
              notes: <NoteModel>[],
              tags: [],
              tagLinks: [],
            ),
      ),
      sortField: _sortField,
      sortDirection: _sortDirection,
      filters: _filters,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final systemOverlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: tokens.canvas,
      systemNavigationBarDividerColor: tokens.canvas,
      systemNavigationBarIconBrightness: isDark
          ? Brightness.light
          : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemOverlayStyle,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          systemOverlayStyle: systemOverlayStyle,
          iconTheme: IconThemeData(color: tokens.textPrimary),
          title: Text(
            'My Notes',
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          centerTitle: false,
          actions: [
            _buildSortMenu(tokens),
            _buildFilterButton(tokens),
            const SizedBox(width: NexusSpacing.xs),
          ],
        ),
        body: SafeArea(
          top: false,
          child: FutureBuilder<NoteDirectoryData>(
            future: _directoryFuture,
            builder: (context, snapshot) {
              final data = _directoryData ?? snapshot.data;
              if (data == null &&
                  snapshot.connectionState == ConnectionState.waiting) {
                return const LoadingView(message: 'Loading notes...');
              }
              if (data == null && snapshot.hasError) {
                return ErrorView(
                  message: 'Failed to load notes.',
                  onRetry: _reloadDirectory,
                );
              }

              return _buildDirectory(
                data ??
                    const NoteDirectoryData(
                      notes: <NoteModel>[],
                      tags: [],
                      tagLinks: [],
                    ),
              );
            },
          ),
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'Create note',
          backgroundColor: tokens.notes,
          foregroundColor: tokens.textInverse,
          onPressed: _openEditor,
          child: NexusIcon(
            NexusIcons.addPlus,
            color: tokens.textInverse,
            size: 23,
            semanticLabel: 'Create note',
          ),
        ),
      ),
    );
  }

  Widget _buildSortMenu(AppThemeTokens tokens) {
    return PopupMenuButton<NoteDirectorySortField>(
      tooltip: 'Sort notes',
      icon: NexusIcon(
        NexusIcons.sort,
        color: tokens.textPrimary,
        size: 23,
        semanticLabel: 'Sort notes',
      ),
      color: tokens.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NexusRadius.lg),
      ),
      onSelected: _selectSort,
      itemBuilder: (menuContext) {
        final menuTokens = menuContext.nexusTokens;
        return NoteDirectorySortField.values
            .map((field) {
              final isSelected = field == _sortField;
              return PopupMenuItem<NoteDirectorySortField>(
                value: field,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _sortFieldLabel(field),
                        style: TextStyle(color: menuTokens.textPrimary),
                      ),
                    ),
                    if (isSelected)
                      Icon(
                        _sortDirection == NoteDirectorySortDirection.ascending
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        color: menuTokens.notes,
                        size: 18,
                      ),
                  ],
                ),
              );
            })
            .toList(growable: false);
      },
    );
  }

  Widget _buildFilterButton(AppThemeTokens tokens) {
    final hasActiveFilters = _filters.hasActiveFilters;
    return IconButton(
      tooltip: hasActiveFilters ? 'Filters active' : 'Filter notes',
      onPressed: () => _showFilters(_currentState()),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          NexusIcon(
            NexusIcons.sliders,
            color: tokens.textPrimary,
            size: 23,
            semanticLabel: hasActiveFilters ? 'Filters active' : 'Filter notes',
          ),
          if (hasActiveFilters)
            Positioned(
              top: -2,
              right: -3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.notes,
                  shape: BoxShape.circle,
                  border: Border.all(color: tokens.canvas, width: 1.5),
                ),
                child: const SizedBox(width: 8, height: 8),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDirectory(NoteDirectoryData data) {
    final tokens = context.nexusTokens;
    final state = _currentState(data);
    final entries = state.filteredEntries;
    final hasNotes = state.snapshot.entries.isNotEmpty;
    if (!hasNotes) {
      return const EmptyState(
        message: 'No notes yet. Create your first note.',
        icon: Icons.note_alt_outlined,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: NexusSpacing.pageInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DirectorySummary(
            label:
                '${_sortFieldLabel(state.sortField)} · ${_sortDirectionLabel(state)}',
            filtersActive: state.filters.hasActiveFilters,
            onClearFilters: state.filters.hasActiveFilters
                ? () => setState(() => _filters = const NoteDirectoryFilters())
                : null,
          ),
          Expanded(
            child: entries.isEmpty
                ? _FilteredEmptyState(
                    onClear: () =>
                        setState(() => _filters = const NoteDirectoryFilters()),
                  )
                : _buildGroupedList(state, tokens),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupedList(NoteDirectoryState state, AppThemeTokens tokens) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        NotificationListener<ScrollStartNotification>(
          onNotification: (_) {
            _setOpenSwipeNote(null);
            return false;
          },
          child: RefreshIndicator.noSpinner(
            onRefresh: _refreshDirectory,
            onStatusChange: _setRefreshStatus,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 112),
              itemCount: state.sections.length,
              itemBuilder: (context, index) {
                final section = state.sections[index];
                return _DirectorySectionGroup(
                  section: section,
                  sortField: state.sortField,
                  topInset: index == 0 ? NexusSpacing.xs : NexusSpacing.xl,
                  openNoteId: _openSwipeNoteId,
                  onOpenSwipeChanged: _setOpenSwipeNote,
                  isPinUpdating: (entry) =>
                      _pinUpdateIds.contains(entry.note.id),
                  onTap: (entry) => _openEditor(note: entry.note),
                  onTogglePin: _togglePinned,
                  onArchive: _archiveNote,
                );
              },
            ),
          ),
        ),
        if (_isRefreshing)
          IgnorePointer(
            child: Semantics(
              label: 'Refreshing notes',
              liveRegion: true,
              child: Container(
                margin: const EdgeInsets.only(top: NexusSpacing.xs),
                padding: const EdgeInsets.all(NexusSpacing.xs),
                decoration: BoxDecoration(
                  color: tokens.surfaceRaised,
                  borderRadius: BorderRadius.circular(NexusRadius.pill),
                  border: Border.all(color: tokens.border),
                ),
                child: NexusMorphLoader(
                  size: NexusLoaderSize.sm,
                  color: tokens.notes,
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _sortFieldLabel(NoteDirectorySortField field) {
    return switch (field) {
      NoteDirectorySortField.lastEdited => 'Last edited',
      NoteDirectorySortField.dateCreated => 'Date created',
      NoteDirectorySortField.title => 'Title',
    };
  }

  String _sortDirectionLabel(NoteDirectoryState state) {
    final isAscending =
        state.sortDirection == NoteDirectorySortDirection.ascending;
    return switch (state.sortField) {
      NoteDirectorySortField.title => isAscending ? 'A–Z' : 'Z–A',
      NoteDirectorySortField.lastEdited || NoteDirectorySortField.dateCreated =>
        isAscending ? 'Oldest first' : 'Newest first',
    };
  }
}

class _DirectorySummary extends StatelessWidget {
  const _DirectorySummary({
    required this.label,
    required this.filtersActive,
    this.onClearFilters,
  });

  final String label;
  final bool filtersActive;
  final VoidCallback? onClearFilters;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: const EdgeInsets.only(
        top: NexusSpacing.xs,
        bottom: NexusSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Sorted by $label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tokens.textSecondary, fontSize: 13),
            ),
          ),
          if (filtersActive)
            TextButton(onPressed: onClearFilters, child: const Text('Clear')),
        ],
      ),
    );
  }
}

class _DirectorySectionGroup extends StatelessWidget {
  const _DirectorySectionGroup({
    required this.section,
    required this.sortField,
    required this.topInset,
    required this.openNoteId,
    required this.onOpenSwipeChanged,
    required this.isPinUpdating,
    required this.onTap,
    required this.onTogglePin,
    required this.onArchive,
  });

  final NoteDirectorySection section;
  final NoteDirectorySortField sortField;
  final double topInset;
  final String? openNoteId;
  final ValueChanged<String?> onOpenSwipeChanged;
  final bool Function(NoteDirectoryEntry entry) isPinUpdating;
  final ValueChanged<NoteDirectoryEntry> onTap;
  final Future<void> Function(NoteDirectoryEntry entry) onTogglePin;
  final Future<void> Function(NoteDirectoryEntry entry) onArchive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final sectionColor = section.isPinned
        ? tokens.notes
        : section.tag == null
        ? tokens.textMuted
        : TagColors.resolve(
            tagId: section.tag!.id,
            colorKey: section.tag!.colorKey,
          ).color;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: NexusSpacing.xs),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: sectionColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: NexusSpacing.xs),
                Text(
                  section.label.toUpperCase(),
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: isDark ? tokens.surface : tokens.surfaceRaised,
              borderRadius: BorderRadius.circular(NexusRadius.lg),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(NexusRadius.lg),
              border: Border.all(color: tokens.border),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(NexusRadius.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (
                    var index = 0;
                    index < section.entries.length;
                    index++
                  ) ...[
                    _DirectoryNoteRow(
                      entry: section.entries[index],
                      showPrimaryTag: section.isPinned,
                      sortField: sortField,
                      isSwipeOpen: openNoteId == section.entries[index].note.id,
                      onSwipeOpenChanged: (isOpen) => onOpenSwipeChanged(
                        isOpen ? section.entries[index].note.id : null,
                      ),
                      isPinUpdating: isPinUpdating(section.entries[index]),
                      onTap: () => onTap(section.entries[index]),
                      onTogglePin: () => onTogglePin(section.entries[index]),
                      onArchive: () => onArchive(section.entries[index]),
                    ),
                    if (index < section.entries.length - 1)
                      Divider(height: 1, color: tokens.border),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectoryNoteRow extends StatelessWidget {
  const _DirectoryNoteRow({
    required this.entry,
    required this.showPrimaryTag,
    required this.sortField,
    required this.isSwipeOpen,
    required this.onSwipeOpenChanged,
    required this.isPinUpdating,
    required this.onTap,
    required this.onTogglePin,
    required this.onArchive,
  });

  final NoteDirectoryEntry entry;
  final bool showPrimaryTag;
  final NoteDirectorySortField sortField;
  final bool isSwipeOpen;
  final ValueChanged<bool> onSwipeOpenChanged;
  final bool isPinUpdating;
  final VoidCallback onTap;
  final Future<void> Function() onTogglePin;
  final Future<void> Function() onArchive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final note = entry.note;
    final hasPdf = entry.hasPdfSource;
    final primaryTag = entry.primaryTag;
    final rowSurface = Theme.of(context).brightness == Brightness.dark
        ? tokens.surface
        : tokens.surfaceRaised;
    final tagColor = primaryTag == null
        ? null
        : TagColors.resolve(
            tagId: primaryTag.id,
            colorKey: primaryTag.colorKey,
          ).color;

    return _NoteSwipeActions(
      key: ValueKey<String>('note-${note.id}'),
      isOpen: isSwipeOpen,
      onOpenChanged: onSwipeOpenChanged,
      isPinUpdating: isPinUpdating,
      isPinned: note.isPinned,
      onTogglePin: onTogglePin,
      onArchive: onArchive,
      child: Material(
        color: rowSurface,
        child: InkWell(
          onTap: () {
            onSwipeOpenChanged(false);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: NexusSpacing.sm,
              vertical: 10,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DirectorySourceIcon(hasPdf: hasPdf),
                const SizedBox(width: NexusSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              note.title.trim().isEmpty
                                  ? 'Untitled note'
                                  : note.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (hasPdf) ...[
                        const SizedBox(height: NexusSpacing.xxs),
                        Row(
                          children: [
                            NexusIcon(
                              NexusIcons.fileDocument,
                              color: tokens.source,
                              size: 14,
                              semanticLabel: 'PDF source',
                            ),
                            const SizedBox(width: NexusSpacing.xxs),
                            Expanded(
                              child: Text(
                                'PDF · ${entry.pdfFileName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.source,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        const SizedBox(height: NexusSpacing.xxs),
                        Text(
                          _notePreview(note.content),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: NexusSpacing.xs),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: NexusSpacing.xs,
                        runSpacing: NexusSpacing.xxs,
                        children: [
                          if (primaryTag != null)
                            _DirectoryTagLabel(
                              label: primaryTag.name,
                              color: tagColor!,
                            ),
                          if (showPrimaryTag && primaryTag == null)
                            Text(
                              'No tag',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (primaryTag != null && entry.tags.length > 1)
                            Text(
                              '+${entry.tags.length - 1}',
                              style: TextStyle(
                                color: tokens.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (primaryTag != null || showPrimaryTag)
                            _MetadataDot(color: tokens.textMuted),
                          Text(
                            _dateMetadataLabel(note, sortField),
                            style: TextStyle(
                              color: tokens.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoteSwipeActions extends StatefulWidget {
  const _NoteSwipeActions({
    super.key,
    required this.child,
    required this.isOpen,
    required this.onOpenChanged,
    required this.isPinned,
    required this.isPinUpdating,
    required this.onTogglePin,
    required this.onArchive,
  });

  final Widget child;
  final bool isOpen;
  final ValueChanged<bool> onOpenChanged;
  final bool isPinned;
  final bool isPinUpdating;
  final Future<void> Function() onTogglePin;
  final Future<void> Function() onArchive;

  @override
  State<_NoteSwipeActions> createState() => _NoteSwipeActionsState();
}

class _NoteSwipeActionsState extends State<_NoteSwipeActions>
    with SingleTickerProviderStateMixin {
  static const _actionWidth = 76.0;
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: NexusMotion.normal,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _NoteSwipeActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOpen != widget.isOpen) _animateTo(widget.isOpen);
  }

  TickerFuture _animateTo(bool open) {
    final target = open ? 1.0 : 0.0;
    final remainingTravel = (target - _controller.value).abs();
    final duration = Duration(
      milliseconds: (140 + (100 * remainingTravel)).round(),
    );
    return _controller.animateTo(
      target,
      curve: NexusMotion.standard,
      duration: duration,
    );
  }

  TickerFuture _requestOpen(bool open) {
    widget.onOpenChanged(open);
    return _animateTo(open);
  }

  Future<void> _togglePin() async {
    HapticFeedback.selectionClick();
    _requestOpen(false);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    await widget.onTogglePin();
  }

  Future<void> _archive() async {
    HapticFeedback.selectionClick();
    _requestOpen(false);
    await widget.onArchive();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final actionsWidth = _actionWidth * 2;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SizedBox(
          width: constraints.maxWidth,
          height: constraints.hasBoundedHeight ? constraints.maxHeight : null,
          child: ClipRect(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _NoteSwipeAction(
                        width: _actionWidth,
                        icon: widget.isPinUpdating
                            ? null
                            : widget.isPinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        label: widget.isPinned ? 'Unpin' : 'Pin',
                        color: tokens.notes,
                        onTap: widget.isPinUpdating
                            ? null
                            : () {
                                _togglePin();
                              },
                        loading: widget.isPinUpdating,
                      ),
                      _NoteSwipeAction(
                        width: _actionWidth,
                        icon: Icons.archive_outlined,
                        label: 'Archive',
                        color: tokens.textSecondary,
                        onTap: _archive,
                      ),
                    ],
                  ),
                ),
                AnimatedBuilder(
                  animation: _controller,
                  child: widget.child,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(-actionsWidth * _controller.value, 0),
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onHorizontalDragUpdate: (details) {
                          final delta = details.primaryDelta ?? 0;
                          _controller.value =
                              (_controller.value - delta / actionsWidth).clamp(
                                0,
                                1,
                              );
                        },
                        onHorizontalDragEnd: (details) {
                          final velocity = details.primaryVelocity ?? 0;
                          _requestOpen(
                            velocity < -250 || _controller.value >= 0.45,
                          );
                        },
                        onHorizontalDragCancel: () =>
                            _requestOpen(widget.isOpen),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NoteSwipeAction extends StatelessWidget {
  const _NoteSwipeAction({
    required this.width,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.loading = false,
  });

  final double width;
  final IconData? icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return SizedBox(
      width: width,
      child: Material(
        color: color.withValues(alpha: 0.16),
        child: InkWell(
          onTap: onTap,
          child: Semantics(
            button: true,
            label: label,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (loading)
                  NexusMorphLoader(size: NexusLoaderSize.sm, color: color)
                else
                  Icon(icon, color: color, size: 21),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DirectorySourceIcon extends StatelessWidget {
  const _DirectorySourceIcon({required this.hasPdf});

  final bool hasPdf;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final color = hasPdf ? tokens.source : tokens.notes;
    final background = hasPdf ? tokens.sourceSoft : tokens.notesSoft;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(NexusRadius.md),
      ),
      alignment: Alignment.center,
      child: NexusIcon(
        hasPdf ? NexusIcons.fileDocument : NexusIcons.note,
        color: color,
        size: 21,
        semanticLabel: hasPdf ? 'PDF note' : 'Note',
      ),
    );
  }
}

class _DirectoryTagLabel extends StatelessWidget {
  const _DirectoryTagLabel({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 136),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(NexusRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetadataDot extends StatelessWidget {
  const _MetadataDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: 3,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.7),
        shape: BoxShape.circle,
      ),
    );
  }
}

class _FilteredEmptyState extends StatelessWidget {
  const _FilteredEmptyState({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(NexusSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.tune_rounded, color: tokens.textMuted, size: 32),
            const SizedBox(height: NexusSpacing.sm),
            Text(
              'No notes match these filters.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: NexusSpacing.xs),
            TextButton(onPressed: onClear, child: const Text('Clear filters')),
          ],
        ),
      ),
    );
  }
}

class _DeleteNoteSheet extends StatefulWidget {
  const _DeleteNoteSheet({
    required this.entry,
    required this.onCancel,
    required this.onDelete,
  });

  final NoteDirectoryEntry entry;
  final VoidCallback onCancel;
  final Future<void> Function() onDelete;

  @override
  State<_DeleteNoteSheet> createState() => _DeleteNoteSheetState();
}

class _DeleteNoteSheetState extends State<_DeleteNoteSheet> {
  var _isDeleting = false;
  String? _errorMessage;

  Future<void> _submitDelete() async {
    if (_isDeleting) return;
    setState(() {
      _isDeleting = true;
      _errorMessage = null;
    });

    try {
      await widget.onDelete();
      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _errorMessage = 'Could not delete the note. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final entry = widget.entry;
    final title = entry.note.title.trim().isEmpty
        ? 'Untitled note'
        : entry.note.title.trim();
    return Container(
      decoration: BoxDecoration(
        color: tokens.surfaceRaised,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NexusRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NexusSpacing.pageInset,
            NexusSpacing.sm,
            NexusSpacing.pageInset,
            NexusSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.borderStrong,
                    borderRadius: BorderRadius.circular(NexusRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: NexusSpacing.lg),
              Row(
                children: [
                  Container(
                    width: NexusSpacing.minTouchTarget,
                    height: NexusSpacing.minTouchTarget,
                    decoration: BoxDecoration(
                      color: tokens.danger.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(NexusRadius.md),
                    ),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      color: tokens.danger,
                    ),
                  ),
                  const SizedBox(width: NexusSpacing.sm),
                  Expanded(
                    child: Text(
                      'Delete “$title”?',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: NexusSpacing.md),
              if (entry.hasPdfSource)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(NexusSpacing.sm),
                  decoration: BoxDecoration(
                    color: tokens.sourceSoft,
                    borderRadius: BorderRadius.circular(NexusRadius.md),
                  ),
                  child: Row(
                    children: [
                      NexusIcon(
                        NexusIcons.fileDocument,
                        color: tokens.source,
                        size: 17,
                        semanticLabel: 'PDF source',
                      ),
                      const SizedBox(width: NexusSpacing.xs),
                      Expanded(
                        child: Text(
                          entry.pdfFileName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.source,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (entry.hasPdfSource) const SizedBox(height: NexusSpacing.md),
              Text(
                entry.hasPdfSource
                    ? 'Its stored PDF source and generated study outputs will also be removed. This cannot be undone.'
                    : 'Its generated study outputs will also be removed. This cannot be undone.',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: NexusSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.danger,
                    foregroundColor: tokens.textInverse,
                  ),
                  onPressed: _isDeleting ? null : _submitDelete,
                  child: AnimatedSwitcher(
                    duration: NexusMotion.quick,
                    child: _isDeleting
                        ? Row(
                            key: const ValueKey<String>('delete-progress'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              NexusMorphLoader(
                                size: NexusLoaderSize.sm,
                                color: tokens.textInverse,
                              ),
                              const SizedBox(width: NexusSpacing.xs),
                              const Text('Deleting note...'),
                            ],
                          )
                        : const Text(
                            'Delete note',
                            key: ValueKey<String>('delete-note'),
                          ),
                  ),
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: NexusSpacing.sm),
                Text(
                  _errorMessage!,
                  style: TextStyle(color: tokens.danger, fontSize: 12),
                ),
              ],
              Center(
                child: TextButton(
                  onPressed: _isDeleting ? null : widget.onCancel,
                  child: const Text('Keep note'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DirectoryFilterSheet extends StatefulWidget {
  const _DirectoryFilterSheet({
    required this.initialFilters,
    required this.state,
  });

  final NoteDirectoryFilters initialFilters;
  final NoteDirectoryState state;

  @override
  State<_DirectoryFilterSheet> createState() => _DirectoryFilterSheetState();
}

class _DirectoryFilterSheetState extends State<_DirectoryFilterSheet> {
  late NoteDirectoryFilters _filters;
  var _isTagPickerOpen = false;
  var _isCategoryPickerOpen = false;

  @override
  void initState() {
    super.initState();
    _filters = widget.initialFilters;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final resultCount = widget.state
        .copyWith(filters: _filters)
        .filteredEntries
        .length;
    return Container(
      decoration: BoxDecoration(
        color: tokens.surfaceRaised,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NexusRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            NexusSpacing.pageInset,
            NexusSpacing.sm,
            NexusSpacing.pageInset,
            MediaQuery.viewInsetsOf(context).bottom + NexusSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.borderStrong,
                    borderRadius: BorderRadius.circular(NexusRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: NexusSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Filter notes',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close filters',
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: tokens.textPrimary),
                  ),
                ],
              ),
              const SizedBox(height: NexusSpacing.lg),
              _FilterLabel('Show'),
              _FilterChoiceWrap<NoteDirectorySourceFilter>(
                value: _filters.source,
                options: const {
                  NoteDirectorySourceFilter.all: 'All notes',
                  NoteDirectorySourceFilter.pdf: 'PDFs',
                },
                onChanged: (source) => setState(
                  () => _filters = _filters.copyWith(source: source),
                ),
              ),
              const SizedBox(height: NexusSpacing.lg),
              Container(
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(NexusRadius.md),
                  border: Border.all(color: tokens.border),
                ),
                child: SwitchListTile.adaptive(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: NexusSpacing.sm,
                  ),
                  title: Text(
                    'Pinned only',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: _filters.pinned == NoteDirectoryPinnedFilter.pinned,
                  activeThumbColor: tokens.notes,
                  activeTrackColor: tokens.notesSoft,
                  onChanged: (enabled) => setState(
                    () => _filters = _filters.copyWith(
                      pinned: enabled
                          ? NoteDirectoryPinnedFilter.pinned
                          : NoteDirectoryPinnedFilter.all,
                    ),
                  ),
                ),
              ),
              if (widget.state.snapshot.availableCategories.isNotEmpty) ...[
                const SizedBox(height: NexusSpacing.lg),
                _FilterSelectionList<String>(
                  label: 'Category',
                  allLabel: 'All categories',
                  value: _filters.category,
                  options: widget.state.snapshot.availableCategories
                      .map(
                        (category) =>
                            _FilterOption(value: category, label: category),
                      )
                      .toList(growable: false),
                  isOpen: _isCategoryPickerOpen,
                  onToggle: () => setState(
                    () => _isCategoryPickerOpen = !_isCategoryPickerOpen,
                  ),
                  onChanged: (category) => setState(() {
                    _filters = _filters.copyWith(
                      category: category,
                      clearCategory: category == null,
                    );
                    _isCategoryPickerOpen = false;
                  }),
                ),
              ],
              if (widget.state.snapshot.availableTags.isNotEmpty) ...[
                const SizedBox(height: NexusSpacing.lg),
                _FilterSelectionList<String>(
                  label: 'Tag',
                  allLabel: 'All tags',
                  value: _filters.tagId,
                  options: widget.state.snapshot.availableTags
                      .map(
                        (tag) => _FilterOption(
                          value: tag.id,
                          label: tag.name,
                          color: TagColors.resolve(
                            tagId: tag.id,
                            colorKey: tag.colorKey,
                          ).color,
                        ),
                      )
                      .toList(growable: false),
                  isOpen: _isTagPickerOpen,
                  onToggle: () =>
                      setState(() => _isTagPickerOpen = !_isTagPickerOpen),
                  onChanged: (tagId) => setState(() {
                    _filters = _filters.copyWith(
                      tagId: tagId,
                      clearTagId: tagId == null,
                    );
                    _isTagPickerOpen = false;
                  }),
                ),
              ],
              const SizedBox(height: NexusSpacing.xl),
              Row(
                children: [
                  TextButton(
                    onPressed: () =>
                        setState(() => _filters = const NoteDirectoryFilters()),
                    child: const Text('Reset'),
                  ),
                  const Spacer(),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.notes,
                      foregroundColor: tokens.textInverse,
                    ),
                    onPressed: () => Navigator.pop(context, _filters),
                    child: Text(
                      resultCount == 1
                          ? 'Show 1 note'
                          : 'Show $resultCount notes',
                    ),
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

class _FilterLabel extends StatelessWidget {
  const _FilterLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: NexusSpacing.xs),
      child: Text(
        label,
        style: TextStyle(
          color: context.nexusTokens.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _FilterChoiceWrap<T> extends StatelessWidget {
  const _FilterChoiceWrap({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Wrap(
      spacing: NexusSpacing.xs,
      runSpacing: NexusSpacing.xs,
      children: options.entries
          .map((entry) {
            final selected = entry.key == value;
            return ChoiceChip(
              label: Text(entry.value),
              selected: selected,
              showCheckmark: true,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              backgroundColor: tokens.surface,
              selectedColor: tokens.notesSoft,
              side: BorderSide(color: selected ? tokens.notes : tokens.border),
              labelStyle: TextStyle(
                color: selected ? tokens.notes : tokens.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              onSelected: (_) => onChanged(entry.key),
            );
          })
          .toList(growable: false),
    );
  }
}

class _FilterSelectionList<T> extends StatelessWidget {
  const _FilterSelectionList({
    required this.label,
    required this.value,
    required this.options,
    required this.allLabel,
    required this.isOpen,
    required this.onToggle,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final String allLabel;
  final List<_FilterOption<T>> options;
  final bool isOpen;
  final VoidCallback onToggle;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    _FilterOption<T>? selectedOption;
    for (final option in options) {
      if (option.value == value) {
        selectedOption = option;
        break;
      }
    }
    final selectedLabel = selectedOption?.label ?? allLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FilterLabel(label),
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(NexusRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(NexusRadius.md),
            onTap: onToggle,
            child: Container(
              constraints: const BoxConstraints(
                minHeight: NexusSpacing.minTouchTarget,
              ),
              padding: const EdgeInsets.symmetric(horizontal: NexusSpacing.sm),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(NexusRadius.md),
                border: Border.all(
                  color: isOpen ? tokens.notes : tokens.border,
                ),
              ),
              child: Row(
                children: [
                  if (selectedOption?.color != null) ...[
                    _FilterColourDot(color: selectedOption!.color!),
                    const SizedBox(width: NexusSpacing.xs),
                  ],
                  Expanded(
                    child: Text(
                      selectedLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: tokens.textPrimary, fontSize: 14),
                    ),
                  ),
                  Icon(
                    isOpen
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: tokens.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (isOpen) ...[
          const SizedBox(height: NexusSpacing.xs),
          Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(NexusRadius.md),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              children: [
                _FilterSelectionOption<T>(
                  label: allLabel,
                  selected: value == null,
                  onTap: () => onChanged(null),
                ),
                for (final option in options)
                  _FilterSelectionOption<T>(
                    label: option.label,
                    color: option.color,
                    selected: option.value == value,
                    onTap: () => onChanged(option.value),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _FilterSelectionOption<T> extends StatelessWidget {
  const _FilterSelectionOption({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: NexusSpacing.minTouchTarget,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: NexusSpacing.sm),
            child: Row(
              children: [
                if (color != null) ...[
                  _FilterColourDot(color: color!),
                  const SizedBox(width: NexusSpacing.xs),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(color: tokens.textPrimary),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_rounded, color: tokens.notes, size: 19),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterColourDot extends StatelessWidget {
  const _FilterColourDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _FilterOption<T> {
  const _FilterOption({required this.value, required this.label, this.color});

  final T value;
  final String label;
  final Color? color;
}

String _dateMetadataLabel(NoteModel note, NoteDirectorySortField sortField) {
  final isCreatedDate = sortField == NoteDirectorySortField.dateCreated;
  final date = isCreatedDate ? note.createdAt : note.updatedAt;
  return '${isCreatedDate ? 'Created' : 'Edited'} ${_formatDate(date)}';
}

String _notePreview(String content) {
  final withoutTagMarkers = content.replaceAll(
    RegExp(r'\[\[[^\]\r\n]*\]\]'),
    ' ',
  );
  final normalized = withoutTagMarkers.replaceAll(RegExp(r'\s+'), ' ').trim();
  return normalized.isEmpty ? 'Empty note' : normalized;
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
