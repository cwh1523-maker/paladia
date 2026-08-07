import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/generated_map_screen.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

enum _ArchiveKind { notes, maps }

class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  final _notesRepository = const NotesRepository();
  final _mapsRepository = const MapsRepository();
  final _selectedIds = <String>{};
  late Future<_ArchiveData> _archiveFuture;
  _ArchiveKind _kind = _ArchiveKind.notes;
  var _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _archiveFuture = _loadArchive();
  }

  Future<_ArchiveData> _loadArchive() async {
    final values = await Future.wait([
      _notesRepository.fetchArchivedNotes(),
      _mapsRepository.fetchArchivedMaps(),
    ]);
    return _ArchiveData(
      notes: values[0] as List<NoteModel>,
      maps: values[1] as List<MapModel>,
    );
  }

  Future<void> _reload() async {
    setState(() {
      _archiveFuture = _loadArchive();
      _selectedIds.clear();
    });
    await _archiveFuture;
  }

  void _selectKind(_ArchiveKind kind) {
    if (_kind == kind) return;
    setState(() {
      _kind = kind;
      _selectedIds.clear();
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (!_selectedIds.add(id)) {
        _selectedIds.remove(id);
      }
    });
  }

  Future<void> _restoreSelected() async {
    if (_selectedIds.isEmpty || _isProcessing) return;
    final ids = _selectedIds.toList(growable: false);
    setState(() => _isProcessing = true);
    try {
      if (_kind == _ArchiveKind.notes) {
        for (final id in ids) {
          await _notesRepository.restoreNote(id);
        }
      } else {
        for (final id in ids) {
          await _mapsRepository.restoreMap(id);
        }
      }
      if (!mounted) return;
      await _reload();
      if (mounted) {
        _showMessage('${ids.length} ${_kind.label(ids.length)} restored.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Could not restore every selected item. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _requestPermanentDelete() async {
    if (_selectedIds.isEmpty || _isProcessing) return;
    final ids = _selectedIds.toList(growable: false);
    final result = await showModalBottomSheet<_ArchiveBatchDeleteResult>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _PermanentDeleteSheet(
        count: ids.length,
        label: _kind.label(ids.length),
        onDelete: () => _deleteSelected(ids),
      ),
    );

    if (result == null || !mounted) return;
    await _reload();
    if (!mounted) return;
    if (result.failedIds.isNotEmpty) {
      setState(() => _selectedIds.addAll(result.failedIds));
    }
    _showMessage(_deleteResultMessage(result));
  }

  Future<_ArchiveBatchDeleteResult> _deleteSelected(List<String> ids) async {
    final failedIds = <String>{};
    var deletedCount = 0;
    for (final id in ids) {
      try {
        if (_kind == _ArchiveKind.notes) {
          await _notesRepository.deleteNote(id);
        } else {
          await _mapsRepository.deleteMap(id);
        }
        deletedCount++;
      } catch (_) {
        failedIds.add(id);
      }
    }
    return _ArchiveBatchDeleteResult(
      deletedCount: deletedCount,
      failedIds: failedIds,
    );
  }

  String _deleteResultMessage(_ArchiveBatchDeleteResult result) {
    final deletedLabel = _kind.label(result.deletedCount);
    if (result.failedIds.isEmpty) {
      return '${result.deletedCount} $deletedLabel deleted permanently.';
    }
    final failedLabel = _kind.label(result.failedIds.length);
    if (result.deletedCount == 0) {
      return 'Could not delete ${result.failedIds.length} $failedLabel. They remain selected for retry.';
    }
    return '${result.deletedCount} $deletedLabel deleted. ${result.failedIds.length} $failedLabel remain selected for retry.';
  }

  Future<void> _openMap(MapModel map) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => GeneratedMapScreen(map: map)),
    );
  }

  Future<void> _showNotePreview(NoteModel note) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ArchivedNotePreviewSheet(note: note),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final selectionMode = _selectedIds.isNotEmpty;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: selectionMode
            ? IconButton(
                tooltip: 'Clear selection',
                onPressed: () => setState(_selectedIds.clear),
                icon: Icon(Icons.close_rounded, color: tokens.textPrimary),
              )
            : null,
        title: Text(
          selectionMode ? '${_selectedIds.length} selected' : 'Archive',
          style: TextStyle(
            color: tokens.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: selectionMode
            ? [
                IconButton(
                  tooltip: 'Restore selected',
                  onPressed: _isProcessing ? null : _restoreSelected,
                  icon: Icon(
                    Icons.unarchive_outlined,
                    color: tokens.textPrimary,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete selected permanently',
                  onPressed: _isProcessing ? null : _requestPermanentDelete,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: tokens.danger,
                  ),
                ),
                const SizedBox(width: NexusSpacing.xs),
              ]
            : null,
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<_ArchiveData>(
          future: _archiveFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const LoadingView(message: 'Loading Archive...');
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: 'Failed to load Archive.',
                onRetry: _reload,
              );
            }
            final data = snapshot.data ?? const _ArchiveData();
            final hasItems = _kind == _ArchiveKind.notes
                ? data.notes.isNotEmpty
                : data.maps.isNotEmpty;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NexusSpacing.pageInset,
                    NexusSpacing.xs,
                    NexusSpacing.pageInset,
                    NexusSpacing.sm,
                  ),
                  child: _ArchiveContentTabs(
                    kind: _kind,
                    onChanged: selectionMode ? null : _selectKind,
                  ),
                ),
                if (!selectionMode && hasItems) const _ArchiveSelectionHint(),
                Expanded(child: _buildList(data)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildList(_ArchiveData data) {
    if (_kind == _ArchiveKind.notes) {
      if (data.notes.isEmpty) {
        return const EmptyState(
          icon: Icons.inventory_2_outlined,
          message: 'No archived notes.',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          NexusSpacing.pageInset,
          NexusSpacing.xs,
          NexusSpacing.pageInset,
          112,
        ),
        itemCount: data.notes.length,
        separatorBuilder: (_, index) => const SizedBox(height: NexusSpacing.xs),
        itemBuilder: (context, index) {
          final note = data.notes[index];
          return _ArchiveRow(
            key: ValueKey<String>('archived-note-${note.id}'),
            title: note.title.trim().isEmpty
                ? 'Untitled note'
                : note.title.trim(),
            subtitle: 'Archived ${_formatDate(note.archivedAt)}',
            icon: note.pdfSource == null
                ? Icons.sticky_note_2_outlined
                : Icons.picture_as_pdf_outlined,
            selected: _selectedIds.contains(note.id),
            onTap: () {
              if (_selectedIds.isNotEmpty) {
                _toggleSelection(note.id);
              } else {
                _showNotePreview(note);
              }
            },
            onLongPress: () {
              HapticFeedback.selectionClick();
              _toggleSelection(note.id);
            },
          );
        },
      );
    }

    if (data.maps.isEmpty) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        message: 'No archived maps.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        NexusSpacing.pageInset,
        NexusSpacing.xs,
        NexusSpacing.pageInset,
        112,
      ),
      itemCount: data.maps.length,
      separatorBuilder: (_, index) => const SizedBox(height: NexusSpacing.xs),
      itemBuilder: (context, index) {
        final map = data.maps[index];
        final archivedWithNote = map.archivedWithNoteId != null;
        return _ArchiveRow(
          key: ValueKey<String>('archived-map-${map.id}'),
          title: map.title.trim().isEmpty
              ? 'Generated Node Map'
              : map.title.trim(),
          subtitle: archivedWithNote
              ? 'Archived with its source note'
              : 'Archived ${_formatDate(map.archivedAt)}',
          icon: Icons.account_tree_outlined,
          selected: _selectedIds.contains(map.id),
          muted: archivedWithNote,
          onTap: () {
            if (_selectedIds.isNotEmpty && !archivedWithNote) {
              _toggleSelection(map.id);
            } else {
              _openMap(map);
            }
          },
          onLongPress: archivedWithNote
              ? () =>
                    _showMessage('Restore its source note to restore this map.')
              : () {
                  HapticFeedback.selectionClick();
                  _toggleSelection(map.id);
                },
        );
      },
    );
  }
}

class _ArchiveSelectionHint extends StatelessWidget {
  const _ArchiveSelectionHint();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NexusSpacing.pageInset,
        0,
        NexusSpacing.pageInset,
        NexusSpacing.xs,
      ),
      child: Row(
        children: [
          Icon(Icons.touch_app_outlined, color: tokens.textMuted, size: 15),
          const SizedBox(width: NexusSpacing.xxs),
          Text(
            'Long-press to select multiple items',
            style: TextStyle(color: tokens.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ArchivedNotePreviewSheet extends StatelessWidget {
  const _ArchivedNotePreviewSheet({required this.note});

  final NoteModel note;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final title = note.title.trim().isEmpty
        ? 'Untitled note'
        : note.title.trim();
    final content = _archivePreviewContent(note.content);
    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.56,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(NexusRadius.sheet),
          ),
          border: Border(top: BorderSide(color: tokens.border)),
        ),
        child: SafeArea(
          top: false,
          child: CustomScrollView(
            controller: scrollController,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NexusSpacing.pageInset,
                    NexusSpacing.sm,
                    NexusSpacing.pageInset,
                    NexusSpacing.md,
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
                            borderRadius: BorderRadius.circular(
                              NexusRadius.pill,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: NexusSpacing.md),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: NexusSpacing.minTouchTarget,
                            height: NexusSpacing.minTouchTarget,
                            decoration: BoxDecoration(
                              color: note.pdfSource == null
                                  ? tokens.notesSoft
                                  : tokens.sourceSoft,
                              borderRadius: BorderRadius.circular(
                                NexusRadius.md,
                              ),
                            ),
                            child: Icon(
                              note.pdfSource == null
                                  ? Icons.sticky_note_2_outlined
                                  : Icons.picture_as_pdf_outlined,
                              color: note.pdfSource == null
                                  ? tokens.notes
                                  : tokens.source,
                            ),
                          ),
                          const SizedBox(width: NexusSpacing.sm),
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
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: NexusSpacing.xxs),
                                Text(
                                  'Archived · Read-only preview',
                                  style: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close preview',
                            onPressed: () => Navigator.pop(context),
                            icon: Icon(
                              Icons.close_rounded,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      if (note.pdfSource != null) ...[
                        const SizedBox(height: NexusSpacing.sm),
                        Row(
                          children: [
                            Icon(
                              Icons.description_outlined,
                              color: tokens.source,
                              size: 16,
                            ),
                            const SizedBox(width: NexusSpacing.xxs),
                            Expanded(
                              child: Text(
                                'PDF · ${note.pdfSource!.fileName}',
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
                      ],
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Divider(height: 1, color: tokens.border),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  NexusSpacing.pageInset,
                  NexusSpacing.md,
                  NexusSpacing.pageInset,
                  NexusSpacing.xl,
                ),
                sliver: SliverToBoxAdapter(
                  child: SelectableText(
                    content.isEmpty
                        ? 'This note has no written content.'
                        : content,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 15,
                      height: 1.58,
                    ),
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

class _ArchiveData {
  const _ArchiveData({
    this.notes = const <NoteModel>[],
    this.maps = const <MapModel>[],
  });

  final List<NoteModel> notes;
  final List<MapModel> maps;
}

class _ArchiveBatchDeleteResult {
  const _ArchiveBatchDeleteResult({
    required this.deletedCount,
    required this.failedIds,
  });

  final int deletedCount;
  final Set<String> failedIds;
}

extension on _ArchiveKind {
  String label(int count) {
    final singular = this == _ArchiveKind.notes ? 'note' : 'map';
    return count == 1 ? singular : '${singular}s';
  }
}

class _ArchiveContentTabs extends StatelessWidget {
  const _ArchiveContentTabs({required this.kind, required this.onChanged});

  final _ArchiveKind kind;
  final ValueChanged<_ArchiveKind>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Column(
      children: [
        Row(
          children: [
            for (final value in _ArchiveKind.values)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: value == kind,
                  label: 'Show archived ${value.label(2)}',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onChanged == null ? null : () => onChanged!(value),
                      child: AnimatedContainer(
                        duration: NexusMotion.quick,
                        curve: NexusMotion.standard,
                        constraints: const BoxConstraints(
                          minHeight: NexusSpacing.minTouchTarget,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: value == kind
                                  ? tokens.notes
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Text(
                          value == _ArchiveKind.notes ? 'Notes' : 'Maps',
                          style: TextStyle(
                            color: value == kind
                                ? tokens.textPrimary
                                : tokens.textSecondary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        Divider(height: 1, color: tokens.border),
      ],
    );
  }
}

class _ArchiveRow extends StatelessWidget {
  const _ArchiveRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
    this.muted = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final bool muted;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Material(
      color: selected ? tokens.notesSoft : tokens.surface,
      borderRadius: BorderRadius.circular(NexusRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(NexusRadius.md),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Semantics(
          selected: selected,
          button: true,
          label: '$title. $subtitle',
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: NexusSpacing.sm,
                vertical: NexusSpacing.xs,
              ),
              child: Row(
                children: [
                  Container(
                    width: NexusSpacing.minTouchTarget,
                    height: NexusSpacing.minTouchTarget,
                    decoration: BoxDecoration(
                      color: tokens.surfaceTint,
                      borderRadius: BorderRadius.circular(NexusRadius.md),
                    ),
                    child: Icon(
                      icon,
                      color: muted ? tokens.textMuted : tokens.notes,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: NexusSpacing.sm),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: muted
                                ? tokens.textSecondary
                                : tokens.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      color: tokens.notes,
                      size: 20,
                    )
                  else if (muted)
                    Icon(
                      Icons.lock_outline_rounded,
                      color: tokens.textMuted,
                      size: 18,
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

class _PermanentDeleteSheet extends StatefulWidget {
  const _PermanentDeleteSheet({
    required this.count,
    required this.label,
    required this.onDelete,
  });

  final int count;
  final String label;
  final Future<_ArchiveBatchDeleteResult> Function() onDelete;

  @override
  State<_PermanentDeleteSheet> createState() => _PermanentDeleteSheetState();
}

class _PermanentDeleteSheetState extends State<_PermanentDeleteSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _holdController;
  var _isDeleting = false;
  var _isHoldNearlyComplete = false;
  var _showStandardConfirmation = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _holdController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _holdController.addListener(_updateHoldStage);
  }

  @override
  void dispose() {
    _holdController.removeListener(_updateHoldStage);
    _holdController.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_isDeleting) return;
    setState(() {
      _isDeleting = true;
      _error = null;
    });
    try {
      final result = await widget.onDelete();
      if (mounted) Navigator.pop(context, result);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _holdController.value = 0;
        _error = 'Could not delete every selected item. Please try again.';
      });
    }
  }

  void _startHold() {
    if (_isDeleting) return;
    if (_isHoldNearlyComplete) {
      setState(() => _isHoldNearlyComplete = false);
    }
    _holdController.forward(from: 0).whenComplete(() {
      if (mounted && _holdController.value == 1) unawaited(_delete());
    });
  }

  void _cancelHold() {
    if (!_isDeleting && _holdController.value < 1) {
      _holdController.reverse();
    }
  }

  void _updateHoldStage() {
    final nearlyComplete = _holdController.value >= 0.78;
    if (nearlyComplete == _isHoldNearlyComplete || !mounted) return;
    setState(() => _isHoldNearlyComplete = nearlyComplete);
    if (nearlyComplete) HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final title = 'Delete ${widget.count} ${widget.label} permanently?';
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
          padding: EdgeInsets.fromLTRB(
            NexusSpacing.pageInset,
            NexusSpacing.sm,
            NexusSpacing.pageInset,
            MediaQuery.viewInsetsOf(context).bottom + NexusSpacing.lg,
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
              Text(
                title,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: NexusSpacing.sm),
              Text(
                'This cannot be undone. Notes also remove their stored PDF sources and generated outputs.',
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: NexusSpacing.lg),
              if (!_showStandardConfirmation)
                _HoldToDeleteButton(
                  controller: _holdController,
                  enabled: !_isDeleting,
                  isNearlyComplete: _isHoldNearlyComplete,
                  onStart: _startHold,
                  onEnd: _cancelHold,
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.danger,
                      foregroundColor: tokens.textInverse,
                    ),
                    onPressed: _isDeleting ? null : _delete,
                    child: const Text('Delete permanently'),
                  ),
                ),
              Center(
                child: TextButton(
                  onPressed: _isDeleting
                      ? null
                      : () => setState(
                          () => _showStandardConfirmation =
                              !_showStandardConfirmation,
                        ),
                  child: Text(
                    _showStandardConfirmation
                        ? 'Use hold to confirm instead'
                        : 'Use standard confirmation',
                  ),
                ),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: tokens.danger, fontSize: 12),
                ),
              Center(
                child: TextButton(
                  onPressed: _isDeleting
                      ? null
                      : () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoldToDeleteButton extends StatelessWidget {
  const _HoldToDeleteButton({
    required this.controller,
    required this.enabled,
    required this.isNearlyComplete,
    required this.onStart,
    required this.onEnd,
  });

  final AnimationController controller;
  final bool enabled;
  final bool isNearlyComplete;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Semantics(
      button: true,
      label: 'Hold to delete permanently for one second',
      child: GestureDetector(
        onTapDown: enabled ? (_) => onStart() : null,
        onTapUp: enabled ? (_) => onEnd() : null,
        onTapCancel: enabled ? onEnd : null,
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) => Container(
            width: double.infinity,
            height: NexusSpacing.minTouchTarget,
            decoration: BoxDecoration(
              color: tokens.danger.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(NexusRadius.md),
              border: Border.all(color: tokens.danger.withValues(alpha: 0.55)),
            ),
            child: Stack(
              children: [
                FractionallySizedBox(
                  widthFactor: controller.value,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.danger,
                      borderRadius: BorderRadius.circular(NexusRadius.md),
                    ),
                  ),
                ),
                Center(
                  child: Builder(
                    builder: (context) {
                      final label = controller.value == 0
                          ? 'Hold to delete permanently'
                          : isNearlyComplete
                          ? 'Almost there...'
                          : 'Keep holding...';
                      return AnimatedSwitcher(
                        duration: NexusMotion.quick,
                        switchInCurve: NexusMotion.standard,
                        switchOutCurve: NexusMotion.exit,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.12),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: AnimatedDefaultTextStyle(
                          duration: NexusMotion.quick,
                          curve: NexusMotion.standard,
                          style: TextStyle(
                            color: controller.value > 0.5
                                ? tokens.textInverse
                                : tokens.danger,
                            fontWeight: FontWeight.w700,
                          ),
                          child: Text(label, key: ValueKey<String>(label)),
                        ),
                      );
                    },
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

String _formatDate(DateTime? value) {
  if (value == null) return 'recently';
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
  final local = value.toLocal();
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}

String _archivePreviewContent(String content) {
  final withoutTagLines = content.replaceAll(
    RegExp(
      r'^\s*tags?\s*:\s*(?:\[\[[^\]\r\n]*\]\]\s*)+$',
      caseSensitive: false,
      multiLine: true,
    ),
    '',
  );
  return withoutTagLines
      .replaceAll(RegExp(r'\[\[[^\]\r\n]*\]\]'), '')
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
