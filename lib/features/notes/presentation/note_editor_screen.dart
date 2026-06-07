import 'package:flutter/material.dart';
import 'package:nexus/core/errors/app_exception.dart';
import 'package:nexus/features/ai/data/ai_map_repository.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';

class NoteEditorScreen extends StatefulWidget {
  const NoteEditorScreen({super.key, this.note});

  final NoteModel? note;

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  static const Color darkCanvas = Color(0xFF1A1918);
  static const Color darkPanel = Color(0xFF1F1F22);
  static const Color primaryPurple = Color(0xFFC8BCF6);
  static const Color textGrey = Color(0xFFC0BFBD);

  final _notesRepository = const NotesRepository();
  final _mapsRepository = const MapsRepository();
  final _aiMapRepository = const AiMapRepository();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();

  NoteModel? _currentNote;
  bool _isSaving = false;
  bool _isGeneratingMap = false;

  bool get _isEditing => _currentNote != null;

  @override
  void initState() {
    super.initState();
    _currentNote = widget.note;
    final note = _currentNote;
    if (note != null) {
      _titleController.text = note.title;
      _contentController.text = note.content;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<bool> _saveNote({
    bool closeAfterSave = true,
    bool showFeedback = true,
  }) async {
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
      if (_isEditing) {
        _currentNote = await _notesRepository.updateNote(
          id: _currentNote!.id,
          title: title,
          content: content,
        );
      } else {
        _currentNote = await _notesRepository.createNote(
          title: title,
          content: content,
        );
      }

      if (!mounted) return false;

      if (closeAfterSave) {
        Navigator.pop(context);
      } else if (showFeedback) {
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

  Future<void> _generateNodeMap([BuildContext? sheetContext]) async {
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
          content: Text('Add a note title before generating a map.'),
        ),
      );
      return;
    }

    final saved = await _saveNote(closeAfterSave: false, showFeedback: false);
    if (!saved) return;

    if (sheetContext != null && sheetContext.mounted) {
      Navigator.pop(sheetContext);
    }

    final note = _currentNote;
    if (note == null) return;

    setState(() {
      _isGeneratingMap = true;
    });

    try {
      final generated = await _aiMapRepository.generateMapFromNote(note);
      await _mapsRepository.createGeneratedMapFromNote(
        noteId: note.id,
        title: generated.mapTitle,
        nodes: generated.nodes,
        edges: generated.edges,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('AI map generated and added to dashboard.'),
        ),
      );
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

  void _showJunkDrawer() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return Container(
          padding: const EdgeInsets.only(
            top: 12,
            bottom: 24,
            left: 16,
            right: 16,
          ),
          decoration: BoxDecoration(
            color: darkPanel,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildFontOption('Ag', 'Default', primaryPurple, true),
                  _buildFontOption('Ag', 'Serif', textGrey, false),
                  _buildFontOption('Ag', 'Mono', textGrey, false),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(color: Colors.white12),
              _buildSheetAction(
                Icons.account_tree_rounded,
                'Generate Node Map',
                primaryPurple,
                onTap: _isGeneratingMap ? null : () => _generateNodeMap(context),
              ),
              _buildSheetAction(
                Icons.picture_as_pdf_outlined,
                'Attach PDF',
                Colors.white,
              ),
              _buildSheetAction(
                Icons.ios_share_rounded,
                'Export to PDF',
                Colors.white,
              ),
              const Divider(color: Colors.white12),
              _buildSheetAction(
                Icons.delete_outline,
                'Move to Bin',
                Colors.redAccent,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Word count: ${_contentController.text.trim().isEmpty ? 0 : _contentController.text.trim().split(RegExp(r'\\s+')).length} words',
                          style: TextStyle(
                            color: textGrey.withValues(alpha: 0.7),
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Last edited by You',
                          style: TextStyle(
                            color: textGrey.withValues(alpha: 0.5),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Draft',
                      style: TextStyle(
                        color: textGrey.withValues(alpha: 0.5),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFontOption(
    String symbol,
    String label,
    Color color,
    bool isSelected,
  ) {
    return Column(
      children: [
        Text(
          symbol,
          style: TextStyle(
            color: color,
            fontSize: 24,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(color: color.withValues(alpha: 0.7), fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildSheetAction(
    IconData icon,
    String title,
    Color color, {
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: color, size: 22),
      title: Text(
        title,
        style: TextStyle(
          color: color,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: darkCanvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          _isEditing ? 'Edit Note' : 'New Note',
          style: TextStyle(
            color: textGrey.withValues(alpha: 0.9),
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _saveNote,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Save',
                    style: TextStyle(
                      color: primaryPurple,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          IconButton(
            icon: const Icon(Icons.more_horiz, color: Colors.white),
            onPressed: _showJunkDrawer,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              TextField(
                controller: _titleController,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
                decoration: const InputDecoration(
                  hintText: 'Untitled note',
                  hintStyle: TextStyle(
                    color: Colors.white54,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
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
              const SizedBox(height: 24),
              Expanded(
                child: TextField(
                  controller: _contentController,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(
                    color: textGrey,
                    fontSize: 16,
                    height: 1.6,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Type your personal notes here...',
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
    );
  }
}
