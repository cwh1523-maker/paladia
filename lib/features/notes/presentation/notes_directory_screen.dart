import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/data/notes_repository.dart';
import 'package:nexus/features/notes/presentation/note_editor_screen.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';
import 'package:nexus/shared/widgets/nexus_icon.dart';

class NotesDirectoryScreen extends StatefulWidget {
  const NotesDirectoryScreen({super.key});

  @override
  State<NotesDirectoryScreen> createState() => _NotesDirectoryScreenState();
}

class _NotesDirectoryScreenState extends State<NotesDirectoryScreen> {
  static const Color darkCanvas = NexusColors.darkCanvas;
  static const Color darkPanel = NexusColors.darkSurfaceRaised;
  static const Color primaryPurple = NexusColors.noteLavender;
  static const Color textGrey = NexusColors.darkTextSecondary;

  final _notesRepository = const NotesRepository();
  late Future<List<NoteModel>> _notesFuture;

  String _currentSort = 'Last Edited';

  @override
  void initState() {
    super.initState();
    _notesFuture = _notesRepository.fetchNotes();
  }

  void _reloadNotes() {
    setState(() {
      _notesFuture = _notesRepository.fetchNotes();
    });
  }

  Future<void> _openEditor({NoteModel? note}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => NoteEditorScreen(note: note)),
    );
    _reloadNotes();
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
          'My Notes',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const NexusIcon(
              NexusIcons.refresh,
              color: Colors.white,
              size: 23,
              semanticLabel: 'Refresh notes',
            ),
            onPressed: _reloadNotes,
          ),
          PopupMenuButton<String>(
            icon: const NexusIcon(
              NexusIcons.filter,
              color: Colors.white,
              size: 23,
              semanticLabel: 'Sort notes',
            ),
            color: darkPanel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (value) {
              setState(() {
                _currentSort = value;
              });
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                value: 'Last Edited',
                child: Text(
                  'Last Edited',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              const PopupMenuItem<String>(
                value: 'Date Created',
                child: Text(
                  'Date Created',
                  style: TextStyle(color: Colors.white),
                ),
              ),
              const PopupMenuItem<String>(
                value: 'Alphabetical (A-Z)',
                child: Text(
                  'Alphabetical (A-Z)',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 8.0,
                  horizontal: 8.0,
                ),
                child: Text(
                  'Sorted by: $_currentSort',
                  style: TextStyle(
                    color: textGrey.withValues(alpha: 0.6),
                    fontSize: 12,
                  ),
                ),
              ),
              Expanded(
                child: FutureBuilder<List<NoteModel>>(
                  future: _notesFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LoadingView(message: 'Loading notes...');
                    }

                    if (snapshot.hasError) {
                      return ErrorView(
                        message: 'Failed to load notes.',
                        onRetry: _reloadNotes,
                      );
                    }

                    final notes = snapshot.data ?? [];
                    if (notes.isEmpty) {
                      return const EmptyState(
                        message: 'No notes yet. Create your first note.',
                        icon: Icons.note_alt_outlined,
                      );
                    }

                    final sortedNotes = _sortNotes(notes);
                    return ListView.builder(
                      itemCount: sortedNotes.length,
                      itemBuilder: (context, index) {
                        return _buildNoteCard(sortedNotes[index]);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: primaryPurple,
        onPressed: () {
          _openEditor();
        },
        child: const NexusIcon(NexusIcons.addPlus, color: darkCanvas, size: 23),
      ),
    );
  }

  List<NoteModel> _sortNotes(List<NoteModel> notes) {
    final sorted = [...notes];
    if (_currentSort == 'Date Created') {
      sorted.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return sorted;
    }
    if (_currentSort == 'Alphabetical (A-Z)') {
      sorted.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
      return sorted;
    }
    sorted.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sorted;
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

  String _formatCategoryLabel(String? category) {
    final value = category?.trim();
    if (value == null || value.isEmpty) {
      return 'Uncategorized';
    }
    if (value.startsWith('PDF: ')) {
      final fileName = value.substring(5).trim();
      return fileName.isEmpty ? 'PDF source' : 'PDF | $fileName';
    }
    return value;
  }

  Widget _buildNoteCard(NoteModel note) {
    return GestureDetector(
      onTap: () {
        _openEditor(note: note);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: darkPanel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 40,
              decoration: BoxDecoration(
                color: note.isPinned ? primaryPurple : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: darkCanvas,
                borderRadius: BorderRadius.circular(10),
              ),
              child: NexusIcon(
                NexusIcons.note,
                color: note.isPinned ? primaryPurple : textGrey,
                size: 23,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.28,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _formatCategoryLabel(note.category),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: primaryPurple.withValues(alpha: 0.8),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        ' • ${_formatDate(note.updatedAt)}',
                        style: TextStyle(
                          color: textGrey.withValues(alpha: 0.5),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (note.isPinned)
              const Icon(
                Icons.push_pin_rounded,
                color: primaryPurple,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}
