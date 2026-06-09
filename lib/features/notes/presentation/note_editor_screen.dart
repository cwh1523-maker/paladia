import 'package:flutter/material.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/features/ai/data/ai_map_repository.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/generated_map_screen.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';

enum _NoteWorkspaceTab { sources, notes, studio }

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, this.note});

  final NoteModel? note;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  static const Color darkCanvas = Color(0xFF1A1918);
  static const Color darkPanel = Color(0xFF1F1F22);
  static const Color darkPanelRaised = Color(0xFF26262B);
  static const Color primaryPurple = Color(0xFFC8BCF6);
  static const Color textGrey = Color(0xFFC0BFBD);
  static const Color softGold = Color(0xFFF2D68A);

  final _notesRepository = const NotesRepository();
  final _mapsRepository = const MapsRepository();
  final _aiMapRepository = const AiMapRepository();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();

  NoteModel? _currentNote;
  Future<List<MapModel>>? _noteMapsFuture;
  bool _isSaving = false;
  bool _isGeneratingMap = false;
  _NoteWorkspaceTab _currentTab = _NoteWorkspaceTab.notes;

  bool get _isEditing => _currentNote != null;
  bool get _hasSavedWorkspace => _currentNote != null;

  String get _displayTitle {
    final title = _titleController.text.trim();
    return title.isEmpty ? 'Untitled Notebook' : title;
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

  @override
  void initState() {
    super.initState();
    _currentNote = widget.note;
    final note = _currentNote;
    if (note != null) {
      _titleController.text = note.title;
      _contentController.text = note.content;
      _noteMapsFuture = _mapsRepository.fetchMapsForNote(note.id);
    }
    _titleController.addListener(_handleDraftChanged);
    _contentController.addListener(_handleDraftChanged);
  }

  @override
  void dispose() {
    _titleController.removeListener(_handleDraftChanged);
    _contentController.removeListener(_handleDraftChanged);
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _handleDraftChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _reloadNoteOutputs() {
    final note = _currentNote;
    if (note == null) return;
    setState(() {
      _noteMapsFuture = _mapsRepository.fetchMapsForNote(note.id);
    });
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Title is required.')));
      return false;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final savedNote = _isEditing
          ? await _notesRepository.updateNote(
              id: _currentNote!.id,
              title: title,
              content: content,
            )
          : await _notesRepository.createNote(title: title, content: content);

      if (!mounted) return false;

      setState(() {
        _currentNote = savedNote;
        _noteMapsFuture = _mapsRepository.fetchMapsForNote(savedNote.id);
      });

      if (showFeedback) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Note saved.')));
      }
      return true;
    } catch (_) {
      if (!mounted) return false;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to save note.')));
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
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Map generation already in progress.')),
      );
      return;
    }

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add a note title before generating a node map.'),
        ),
      );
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
      _reloadNoteOutputs();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Node map generated for this workspace.'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () {
              _openGeneratedMap(createdMap);
            },
          ),
        ),
      );
      setState(() {
        _currentTab = _NoteWorkspaceTab.studio;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to generate AI map.')),
      );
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
    setState(() {
      _currentTab = tab;
    });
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

  Widget _buildSourcesTab() {
    return SingleChildScrollView(
      key: const ValueKey<String>('sources'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionLabel('Active Source'),
          _InfoCard(
            icon: Icons.description_outlined,
            iconTint: primaryPurple,
            title: _displayTitle,
            subtitle:
                'Your written note is the live study source for Studio generation today.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MetaChip(
                      label: _hasSavedWorkspace ? 'Saved workspace' : 'Draft workspace',
                    ),
                    _MetaChip(label: '$_wordCount words'),
                    _MetaChip(label: 'Text note'),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  _contentPreview,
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
            icon: Icons.upload_file_outlined,
            iconTint: softGold,
            title: 'File uploads come next',
            subtitle:
                'PDFs, slides, case files, and other sources will live here later without changing your Studio flow.',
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
                  child: const Text(
                    'No uploaded files yet. For now, keep building and testing the note-based source flow first.',
                    style: TextStyle(
                      color: textGrey,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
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
                  detail: 'Generate outputs like node maps from the chosen source',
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
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MetaChip(label: _hasSavedWorkspace ? 'Saved workspace' : 'Draft workspace'),
              _MetaChip(label: '$_wordCount words'),
              if (_currentNote != null)
                _MetaChip(label: 'Updated ${_formatDate(_currentNote!.updatedAt)}'),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              decoration: BoxDecoration(
                color: darkPanel,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Colors.white10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _titleController,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Untitled notebook',
                      hintStyle: TextStyle(
                        color: Colors.white38,
                        fontSize: 28,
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
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Write and refine the note that powers this workspace.',
                    style: TextStyle(
                      color: textGrey.withValues(alpha: 0.82),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Divider(color: Colors.white.withValues(alpha: 0.08), height: 1),
                  const SizedBox(height: 18),
                  Expanded(
                    child: TextField(
                      controller: _contentController,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      keyboardType: TextInputType.multiline,
                      style: const TextStyle(
                        color: textGrey,
                        fontSize: 16,
                        height: 1.65,
                      ),
                      decoration: const InputDecoration(
                        hintText:
                            'Capture explanations, examples, definitions, or study points here...',
                        hintStyle: TextStyle(color: Colors.white24, fontSize: 16),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        isCollapsed: true,
                        contentPadding: EdgeInsets.zero,
                        filled: false,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _hasSavedWorkspace
                ? 'Studio uses the latest saved note content when generating outputs.'
                : 'Save once to turn this draft into a workspace that Studio can generate from.',
            style: TextStyle(
              color: textGrey.withValues(alpha: 0.68),
              fontSize: 12,
              height: 1.45,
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
              _buildSectionLabel('Generate'),
              _StudioActionCard(
                icon: Icons.account_tree_rounded,
                iconTint: primaryPurple,
                title: 'Node Map',
                subtitle:
                    'Turn this note into a visual map with cleaner concept links and saved output history.',
                statusLabel: _hasSavedWorkspace
                    ? (latestMap == null ? 'Ready to generate' : 'Ready to regenerate')
                    : 'Save note first',
                primaryActionLabel: latestMap == null ? 'Generate' : 'Regenerate',
                onPrimaryAction: !_hasSavedWorkspace || _isGeneratingMap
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: darkCanvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  _HeaderIconButton(
                    icon: Icons.arrow_back_rounded,
                    onPressed: () => Navigator.pop(context),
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
                        const SizedBox(height: 2),
                        Text(
                          _currentTab == _NoteWorkspaceTab.sources
                              ? 'Track what this workspace studies from'
                              : _currentTab == _NoteWorkspaceTab.notes
                              ? 'Write and refine the source note'
                              : 'Generate and reopen saved outputs',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textGrey.withValues(alpha: 0.82),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: _isSaving ? null : () => _saveNote(),
                    style: TextButton.styleFrom(
                      backgroundColor: primaryPurple.withValues(alpha: 0.14),
                      foregroundColor: primaryPurple,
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
                        : const Text(
                            'Save',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetaChip(label: _hasSavedWorkspace ? 'Saved' : 'Draft'),
                  _MetaChip(label: '$_wordCount words'),
                  _MetaChip(
                    label: _hasSavedWorkspace ? 'Studio linked' : 'Studio pending',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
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
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: darkPanelRaised,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 16,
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
          if (child is! SizedBox) ...[
            const SizedBox(height: 18),
            child,
          ],
        ],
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
    final hasActions = primaryActionLabel != null || secondaryActionLabel != null;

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
                              style: const TextStyle(fontWeight: FontWeight.w700),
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
                  color: _NoteEditorScreenState.primaryPurple.withValues(alpha: 0.12),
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
                        color: _NoteEditorScreenState.textGrey.withValues(alpha: 0.78),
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
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? _NoteEditorScreenState.primaryPurple
                : Colors.transparent,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: isSelected
                    ? _NoteEditorScreenState.darkCanvas
                    : _NoteEditorScreenState.textGrey,
                size: 20,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: isSelected
                      ? _NoteEditorScreenState.darkCanvas
                      : _NoteEditorScreenState.textGrey,
                  fontSize: 12,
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
                const TextSpan(
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(text: '$title: '),
                TextSpan(
                  text: detail,
                  style: TextStyle(
                    color: _NoteEditorScreenState.textGrey.withValues(alpha: 0.82),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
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

Widget _buildSectionLabel(String title) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      title,
      style: TextStyle(
        color: _NoteEditorScreenState.textGrey.withValues(alpha: 0.88),
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
      ),
    ),
  );
}
