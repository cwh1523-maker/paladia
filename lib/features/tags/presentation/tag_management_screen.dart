import 'dart:async';

import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/maps/presentation/main_graph_hint_store.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';
import 'package:nexus/features/notes/presentation/note_editor_screen.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/features/tags/data/tag_parser.dart';
import 'package:nexus/features/tags/data/tags_repository.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

class TagManagementScreen extends StatefulWidget {
  const TagManagementScreen({super.key});

  @override
  State<TagManagementScreen> createState() => _TagManagementScreenState();
}

class _TagManagementScreenState extends State<TagManagementScreen> {
  static const darkCanvas = NexusColors.darkCanvas;
  static const darkPanel = NexusColors.darkSurfaceRaised;
  static const primaryPurple = NexusColors.noteLavender;
  static const textGrey = NexusColors.darkTextSecondary;

  final _tagsRepository = const TagsRepository();
  final _notesRepository = const NotesRepository();
  final _mainGraphHintStore = const MainGraphHintStore();
  final _searchController = TextEditingController();

  late Future<_TagManagementData> _dataFuture;
  String _query = '';
  String? _selectedTagId;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
    _searchController.addListener(_handleSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_handleSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<_TagManagementData> _loadData() async {
    final results = await Future.wait<Object>([
      _tagsRepository.fetchTags(),
      _tagsRepository.fetchNoteTagLinks(),
      _notesRepository.fetchNotes(),
    ]);
    var noteTagLinks = results[1] as List<NoteTagLinkModel>;
    final notes = results[2] as List<NoteModel>;
    final activeNoteIds = notes.map((note) => note.id).toSet();
    final staleNoteIds = noteTagLinks
        .map((link) => link.noteId)
        .where((noteId) => !activeNoteIds.contains(noteId))
        .toSet();
    if (staleNoteIds.isNotEmpty) {
      for (final noteId in staleNoteIds) {
        await _tagsRepository.deleteLinksForNote(noteId);
      }
      noteTagLinks = await _tagsRepository.fetchNoteTagLinks();
    }

    return _TagManagementData(
      tags: results[0] as List<TagModel>,
      noteTagLinks: noteTagLinks,
      notes: notes,
    );
  }

  void _reload() {
    setState(() {
      _dataFuture = _loadData();
    });
  }

  void _handleSearchChanged() {
    setState(() {
      _query = _searchController.text;
      _selectedTagId = null;
    });
  }

  Future<void> _openEditor(NoteModel note) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => NoteEditorScreen(note: note)),
    );
    if (!mounted) return;
    _reload();
  }

  Future<void> _renameTag(TagModel tag) async {
    final nextName = await _showRenameTagDialog(tag);
    if (nextName == null) return;

    try {
      await _tagsRepository.renameTag(tagId: tag.id, newName: nextName);
      if (!mounted) return;
      setState(() {
        _selectedTagId = tag.id;
        _dataFuture = _loadData();
      });
      _showSnackBar('Tag renamed.');
    } catch (_) {
      if (!mounted) return;
      _showSnackBar('Unable to rename tag.');
    }
  }

  Future<void> _deleteTag(TagModel tag) async {
    final confirmationName = await _showDeleteTagDialog(tag);
    if (confirmationName == null) return;

    try {
      await _tagsRepository.deleteTag(
        tagId: tag.id,
        confirmationName: confirmationName,
      );
      if (!mounted) return;
      setState(() {
        _selectedTagId = null;
        _dataFuture = _loadData();
      });
      _showSnackBar('Tag deleted.');
    } catch (_) {
      if (!mounted) return;
      _showSnackBar('Unable to delete tag.');
    }
  }

  Future<String?> _showRenameTagDialog(TagModel tag) {
    return showDialog<String>(
      context: context,
      builder: (_) => _TagMutationDialog.rename(tagName: tag.name),
    );
  }

  Future<String?> _showDeleteTagDialog(TagModel tag) {
    return showDialog<String>(
      context: context,
      builder: (_) => _TagMutationDialog.delete(tagName: tag.name),
    );
  }

  Future<void> _showGraphHintInfo() async {
    await _mainGraphHintStore.setOneNoteHintDismissed(false);
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: darkPanel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
          ),
          titlePadding: const EdgeInsets.fromLTRB(22, 20, 14, 0),
          contentPadding: const EdgeInsets.fromLTRB(22, 10, 22, 4),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          title: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF45B1E8).withValues(alpha: 0.12),
                  border: Border.all(
                    color: const Color(0xFF45B1E8).withValues(alpha: 0.28),
                  ),
                ),
                child: const Icon(
                  Icons.info_outline_rounded,
                  color: Color(0xFF9EDBFF),
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Graph hint',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'One note added\nAdd tags like [[exam]] or create another note to see connections form.',
            style: TextStyle(
              color: textGrey,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: darkCanvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Tags',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Graph hint',
            onPressed: () => unawaited(_showGraphHintInfo()),
            icon: const Icon(Icons.info_outline_rounded),
          ),
          IconButton(
            tooltip: 'Refresh tags',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<_TagManagementData>(
          future: _dataFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LoadingView(message: 'Loading tags...');
            }
            if (snapshot.hasError) {
              return ErrorView(
                message: 'Failed to load tags.',
                onRetry: _reload,
              );
            }

            final data = snapshot.data;
            if (data == null || data.tags.isEmpty) {
              return _buildShell(
                child: const Expanded(
                  child: EmptyState(
                    message: 'No tags saved yet.',
                    icon: Icons.sell_outlined,
                  ),
                ),
              );
            }

            return _buildShell(child: Expanded(child: _buildBody(data)));
          },
        ),
      ),
    );
  }

  Widget _buildShell({required Widget child}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_buildSearchField(), const SizedBox(height: 16), child],
      ),
    );
  }

  Widget _buildSearchField() {
    return SizedBox(
      height: 56,
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        cursorColor: primaryPurple,
        decoration: InputDecoration(
          hintText: 'Search tags or notes',
          hintStyle: TextStyle(color: textGrey.withValues(alpha: 0.58)),
          prefixIcon: const Icon(Icons.search_rounded, color: textGrey),
          suffixIcon: _query.trim().isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: _searchController.clear,
                  icon: const Icon(Icons.close_rounded, color: textGrey),
                ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 15,
          ),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.045),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide(
              color: primaryPurple.withValues(alpha: 0.46),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(_TagManagementData data) {
    final query = _query.trim();
    if (query.isNotEmpty) {
      return _buildSearchResults(data, query);
    }

    final selectedTag = data.tagById[_selectedTagId];
    if (selectedTag != null) {
      return _buildSelectedTagNotes(data, selectedTag);
    }

    return _buildTagCloud(data);
  }

  Widget _buildTagCloud(_TagManagementData data) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Browse tags',
            style: TextStyle(
              color: textGrey.withValues(alpha: 0.7),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final tag in data.tags)
                _TagPill(
                  label: tag.name,
                  noteCount: data.noteCountForTag(tag.id),
                  onTap: () => setState(() => _selectedTagId = tag.id),
                ),
            ],
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  Widget _buildSearchResults(_TagManagementData data, String query) {
    final mode = query.startsWith('::tag')
        ? _TagSearchMode.tags
        : query.startsWith('::note')
        ? _TagSearchMode.notes
        : _TagSearchMode.all;
    final term = query
        .replaceFirst(RegExp(r'^::tag\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^::note\s*', caseSensitive: false), '')
        .trim()
        .toLowerCase();
    final tagResults = mode == _TagSearchMode.notes
        ? const <TagModel>[]
        : data.tags
              .where((tag) => tag.name.toLowerCase().contains(term))
              .toList(growable: false);
    final noteResults = mode == _TagSearchMode.tags
        ? const <NoteModel>[]
        : data.notes
              .where((note) => note.title.toLowerCase().contains(term))
              .toList(growable: false);
    final resultCount = tagResults.length + noteResults.length;

    if (resultCount == 0) {
      return const EmptyState(
        message: 'No tags or notes matched.',
        icon: Icons.search_off_rounded,
      );
    }

    return ListView(
      children: [
        for (final tag in tagResults) ...[
          _buildTagRow(
            tag: tag,
            noteCount: data.noteCountForTag(tag.id),
            resultPrefix: '::tag',
            onTap: () => setState(() {
              _searchController.clear();
              _selectedTagId = tag.id;
            }),
          ),
          const SizedBox(height: 10),
        ],
        for (final note in noteResults) ...[
          _buildNoteRow(note: note, resultPrefix: '::note', tagName: null),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildSelectedTagNotes(_TagManagementData data, TagModel tag) {
    final notes = data.notesForTag(tag.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back to tags',
              onPressed: () => setState(() => _selectedTagId = null),
              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tag.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Rename tag',
              onPressed: () => _renameTag(tag),
              icon: const Icon(Icons.edit_outlined, color: primaryPurple),
            ),
            IconButton(
              tooltip: 'Delete tag',
              onPressed: () => _deleteTag(tag),
              icon: const Icon(Icons.delete_outline_rounded, color: textGrey),
            ),
            _buildCountChip('${notes.length} notes'),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: notes.isEmpty
              ? const EmptyState(
                  message: 'No notes currently use this tag.',
                  icon: Icons.note_alt_outlined,
                )
              : ListView.separated(
                  itemCount: notes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => _buildNoteRow(
                    note: notes[index],
                    resultPrefix: null,
                    tagName: tag.name,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildTagRow({
    required TagModel tag,
    required int noteCount,
    required String? resultPrefix,
    required VoidCallback onTap,
  }) {
    return _SurfaceRow(
      icon: Icons.sell_outlined,
      iconColor: primaryPurple,
      title: tag.name,
      subtitle: resultPrefix,
      trailing: _buildCountChip('$noteCount'),
      onTap: onTap,
    );
  }

  Widget _buildNoteRow({
    required NoteModel note,
    required String? resultPrefix,
    required String? tagName,
  }) {
    return _SurfaceRow(
      icon: Icons.description_outlined,
      iconColor: const Color(0xFFA4C7E9),
      title: note.title.trim().isEmpty ? 'Untitled Note' : note.title,
      subtitle: resultPrefix ?? tagName,
      trailing: const Icon(Icons.chevron_right_rounded, color: textGrey),
      onTap: () => _openEditor(note),
    );
  }

  Widget _buildCountChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textGrey.withValues(alpha: 0.82),
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

enum _TagSearchMode { all, tags, notes }

enum _TagMutationMode { rename, delete }

class _TagMutationDialog extends StatefulWidget {
  const _TagMutationDialog.rename({required this.tagName})
    : mode = _TagMutationMode.rename;

  const _TagMutationDialog.delete({required this.tagName})
    : mode = _TagMutationMode.delete;

  final String tagName;
  final _TagMutationMode mode;

  @override
  State<_TagMutationDialog> createState() => _TagMutationDialogState();
}

class _TagMutationDialogState extends State<_TagMutationDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  bool get _isDelete => widget.mode == _TagMutationMode.delete;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: _isDelete ? '' : widget.tagName,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_isDelete) {
      final value = _controller.text;
      if (value != widget.tagName) {
        setState(() => _errorText = 'Name does not match.');
        return;
      }
      Navigator.of(context).pop(value);
      return;
    }

    final value = _controller.text.trim();
    if (TagParser.normalize(value) == null) {
      setState(() => _errorText = 'Use a plain tag name.');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final title = _isDelete ? 'Delete tag' : 'Rename tag';
    final confirmLabel = _isDelete ? 'Delete' : 'Rename';
    final fieldLabel = _isDelete ? 'Exact tag name' : 'Tag name';

    return AlertDialog(
      backgroundColor: _TagManagementScreenState.darkPanel,
      title: Text(
        title,
        style: const TextStyle(color: Colors.white),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isDelete) ...[
            Text(
              'Type the exact tag name to delete it.',
              style: TextStyle(
                color: _TagManagementScreenState.textGrey.withValues(
                  alpha: 0.82,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.tagName,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            style: const TextStyle(color: Colors.white),
            cursorColor: _TagManagementScreenState.primaryPurple,
            decoration: InputDecoration(
              labelText: fieldLabel,
              labelStyle: const TextStyle(
                color: _TagManagementScreenState.textGrey,
              ),
              errorText: _errorText,
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.045),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.1),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: _TagManagementScreenState.primaryPurple.withValues(
                    alpha: 0.62,
                  ),
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE87979)),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE87979)),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}

class _SurfaceRow extends StatelessWidget {
  const _SurfaceRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        splashColor: _TagManagementScreenState.primaryPurple.withValues(
          alpha: 0.1,
        ),
        highlightColor: _TagManagementScreenState.primaryPurple.withValues(
          alpha: 0.05,
        ),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: _TagManagementScreenState.darkPanel.withValues(alpha: 0.84),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          ),
          child: Row(
            children: [
              Icon(icon, color: iconColor, size: 21),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _TagManagementScreenState.textGrey.withValues(
                            alpha: 0.68,
                          ),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({
    required this.label,
    required this.noteCount,
    required this.onTap,
  });

  final String label;
  final int noteCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width - 48;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        splashColor: _TagManagementScreenState.primaryPurple.withValues(
          alpha: 0.1,
        ),
        highlightColor: _TagManagementScreenState.primaryPurple.withValues(
          alpha: 0.06,
        ),
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          padding: const EdgeInsets.fromLTRB(13, 9, 10, 9),
          decoration: BoxDecoration(
            color: _TagManagementScreenState.primaryPurple.withValues(
              alpha: 0.15,
            ),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: _TagManagementScreenState.primaryPurple.withValues(
                alpha: 0.34,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.sell_outlined,
                color: _TagManagementScreenState.primaryPurple.withValues(
                  alpha: 0.92,
                ),
                size: 17,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '#$label',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: Text(
                  '$noteCount',
                  style: TextStyle(
                    color: _TagManagementScreenState.textGrey.withValues(
                      alpha: 0.9,
                    ),
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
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

class _TagManagementData {
  _TagManagementData({
    required this.tags,
    required this.noteTagLinks,
    required this.notes,
  }) {
    tagById = {for (final tag in tags) tag.id: tag};
    noteById = {for (final note in notes) note.id: note};
    noteIdsByTagId = <String, Set<String>>{};
    for (final link in noteTagLinks) {
      if (!tagById.containsKey(link.tagId) || !noteById.containsKey(link.noteId)) {
        continue;
      }
      noteIdsByTagId.putIfAbsent(link.tagId, () => <String>{}).add(link.noteId);
    }
  }

  final List<TagModel> tags;
  final List<NoteTagLinkModel> noteTagLinks;
  final List<NoteModel> notes;
  late final Map<String, TagModel> tagById;
  late final Map<String, NoteModel> noteById;
  late final Map<String, Set<String>> noteIdsByTagId;

  int noteCountForTag(String tagId) {
    return noteIdsByTagId[tagId]?.length ?? 0;
  }

  List<NoteModel> notesForTag(String tagId) {
    final noteIds = noteIdsByTagId[tagId] ?? const <String>{};
    return notes
        .where((note) => noteIds.contains(note.id))
        .toList(growable: false);
  }
}
