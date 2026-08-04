import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/maps/presentation/main_graph_hint_store.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';
import 'package:nexus/features/notes/presentation/note_editor_screen.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/features/tags/data/tag_color.dart';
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
  final _tagsRepository = const TagsRepository();
  final _notesRepository = const NotesRepository();
  final _mainGraphHintStore = const MainGraphHintStore();
  final _searchController = TextEditingController();

  late Future<_TagManagementData> _dataFuture;
  String _query = '';
  String? _selectedTagId;
  String? _colourConfirmationTagId;
  String? _colourConfirmationLabel;
  Timer? _colourConfirmationTimer;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
    _searchController.addListener(_handleSearchChanged);
  }

  @override
  void dispose() {
    _colourConfirmationTimer?.cancel();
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

  Future<void> _changeTagColor(TagModel tag) async {
    final selection = await showModalBottomSheet<_TagColorSelection>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _TagColorPickerSheet(tag: tag),
    );
    if (selection == null) return;

    try {
      await _tagsRepository.updateTagColor(
        tagId: tag.id,
        colorKey: selection.colorKey,
      );
      if (!mounted) return;
      setState(() {
        _selectedTagId = tag.id;
        _dataFuture = _loadData();
        _colourConfirmationTagId = tag.id;
        _colourConfirmationLabel = selection.label;
      });
      _colourConfirmationTimer?.cancel();
      _colourConfirmationTimer = Timer(const Duration(seconds: 4), () {
        if (!mounted) return;
        setState(() {
          _colourConfirmationTagId = null;
          _colourConfirmationLabel = null;
        });
      });
    } catch (_) {
      if (!mounted) return;
      _showSnackBar('Unable to update tag colour.');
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
        final tokens = context.nexusTokens;
        return AlertDialog(
          backgroundColor: tokens.surfaceRaised,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: tokens.border),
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
                  color: tokens.brand.withValues(alpha: 0.12),
                  border: Border.all(
                    color: tokens.brand.withValues(alpha: 0.28),
                  ),
                ),
                child: Icon(
                  Icons.info_outline_rounded,
                  color: tokens.brand,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Graph hint',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'One note added\nAdd tags like [[exam]] or create another note to see connections form.',
            style: TextStyle(
              color: tokens.textSecondary,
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
    final tokens = context.nexusTokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final systemOverlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: tokens.canvas,
      systemNavigationBarDividerColor: tokens.canvas,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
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
          'Tags',
          style: TextStyle(
            color: tokens.textPrimary,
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
    ));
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
    final tokens = context.nexusTokens;
    return SizedBox(
      height: 56,
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        style: TextStyle(
          color: tokens.textPrimary,
          fontWeight: FontWeight.w600,
        ),
        cursorColor: tokens.notes,
        decoration: InputDecoration(
          hintText: 'Search tags or notes',
          hintStyle: TextStyle(color: tokens.textMuted),
          prefixIcon: Icon(Icons.search_rounded, color: tokens.textSecondary),
          suffixIcon: _query.trim().isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: _searchController.clear,
                  icon: Icon(Icons.close_rounded, color: tokens.textSecondary),
                ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 15,
          ),
          filled: true,
          fillColor: tokens.surfaceRaised,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide(color: tokens.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide(color: tokens.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide(
              color: tokens.notes,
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
    final tokens = context.nexusTokens;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Browse tags',
            style: TextStyle(
              color: tokens.textSecondary,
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
                  color: TagColors.resolve(
                    tagId: tag.id,
                    colorKey: tag.colorKey,
                  ).color,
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
    final tokens = context.nexusTokens;
    final notes = data.notesForTag(tag.id);
    final tagColor = TagColors.resolve(
      tagId: tag.id,
      colorKey: tag.colorKey,
    ).color;
    final showColourConfirmation = _colourConfirmationTagId == tag.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Back to tags',
              onPressed: () => setState(() => _selectedTagId = null),
              icon: Icon(Icons.arrow_back_rounded, color: tokens.textPrimary),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tag.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Change tag colour',
              onPressed: () => _changeTagColor(tag),
              icon: Icon(
                Icons.palette_outlined,
                color: tagColor,
              ),
            ),
            IconButton(
              tooltip: 'Rename tag',
              onPressed: () => _renameTag(tag),
              icon: Icon(Icons.edit_outlined, color: tokens.notes),
            ),
            IconButton(
              tooltip: 'Delete tag',
              onPressed: () => _deleteTag(tag),
              icon: Icon(
                Icons.delete_outline_rounded,
                color: tokens.textSecondary,
              ),
            ),
            _buildCountChip('${notes.length} notes'),
          ],
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: showColourConfirmation
              ? Padding(
                  key: ValueKey('tag-colour-confirmation-${tag.id}'),
                  padding: const EdgeInsets.only(top: 10),
                  child: Semantics(
                    liveRegion: true,
                    label: 'Tag colour set to $_colourConfirmationLabel',
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: tagColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: tagColor.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_rounded, color: tagColor, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Colour set to $_colourConfirmationLabel',
                              style: TextStyle(
                                color: tokens.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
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
    final tagColor = TagColors.resolve(
      tagId: tag.id,
      colorKey: tag.colorKey,
    ).color;
    return _SurfaceRow(
      icon: Icons.sell_outlined,
      iconColor: tagColor,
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
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: context.nexusTokens.textSecondary,
      ),
      onTap: () => _openEditor(note),
    );
  }

  Widget _buildCountChip(String label) {
    final tokens = context.nexusTokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.border),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: tokens.textSecondary,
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
    final tokens = context.nexusTokens;

    return AlertDialog(
      backgroundColor: tokens.surfaceRaised,
      title: Text(
        title,
        style: TextStyle(color: tokens.textPrimary),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isDelete) ...[
            Text(
              'Type the exact tag name to delete it.',
              style: TextStyle(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.tagName,
              style: TextStyle(
                color: tokens.textPrimary,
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
            style: TextStyle(color: tokens.textPrimary),
            cursorColor: tokens.notes,
            decoration: InputDecoration(
              labelText: fieldLabel,
              labelStyle: TextStyle(color: tokens.textSecondary),
              errorText: _errorText,
              filled: true,
              fillColor: tokens.surfaceTint,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: tokens.border,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: tokens.notes,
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
    final tokens = context.nexusTokens;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        splashColor: tokens.notes.withValues(alpha: 0.1),
        highlightColor: tokens.notes.withValues(alpha: 0.05),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: tokens.surfaceRaised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textSecondary,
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
    required this.color,
    required this.noteCount,
    required this.onTap,
  });

  final String label;
  final Color color;
  final int noteCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final maxWidth = MediaQuery.sizeOf(context).width - 48;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        splashColor: color.withValues(alpha: 0.1),
        highlightColor: color.withValues(alpha: 0.06),
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          padding: const EdgeInsets.fromLTRB(13, 9, 10, 9),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: color.withValues(alpha: 0.34),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.sell_outlined,
                color: color.withValues(alpha: 0.92),
                size: 17,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '#$label',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: tokens.surfaceStrong,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: tokens.border),
                ),
                child: Text(
                  '$noteCount',
                  style: TextStyle(
                    color: tokens.textSecondary,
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

class _TagColorSelection {
  const _TagColorSelection({required this.colorKey, required this.label});

  final String? colorKey;
  final String label;
}

class _TagColorPickerSheet extends StatelessWidget {
  const _TagColorPickerSheet({required this.tag});

  final TagModel tag;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final current = TagColors.resolve(
      tagId: tag.id,
      colorKey: tag.colorKey,
    );
    final automatic = tag.colorKey == null;

    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
        decoration: BoxDecoration(
          color: tokens.surfaceRaised,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.borderStrong,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Tag colour',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '#${tag.name}',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                _TagColorChoice(
                  label: 'Automatic',
                  color: current.color,
                  selected: automatic,
                  automatic: true,
                  onTap: () => Navigator.pop(
                    context,
                    const _TagColorSelection(
                      colorKey: null,
                      label: 'Automatic',
                    ),
                  ),
                ),
                for (final option in TagColors.options)
                  _TagColorChoice(
                    label: option.label,
                    color: option.color,
                    selected: tag.colorKey == option.key,
                    onTap: () => Navigator.pop(
                      context,
                      _TagColorSelection(
                        colorKey: option.key,
                        label: option.label,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Automatic keeps a stable colour for this tag. You can change it any time.',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagColorChoice extends StatelessWidget {
  const _TagColorChoice({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.automatic = false,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final bool automatic;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label tag colour${selected ? ', selected' : ''}',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 52,
            height: 52,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: automatic
                    ? tokens.surfaceTint
                    : color.withValues(alpha: 0.88),
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? tokens.textPrimary : color.withValues(alpha: 0.72),
                  width: selected ? 2.5 : 1.2,
                ),
              ),
              child: Icon(
                selected
                    ? Icons.check_rounded
                    : automatic
                    ? Icons.auto_awesome_rounded
                    : Icons.circle,
                color: selected ? tokens.textPrimary : color.withValues(alpha: 0.72),
                size: selected ? 28 : automatic ? 20 : 10,
              ),
            ),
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
