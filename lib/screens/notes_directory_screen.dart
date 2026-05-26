import 'package:flutter/material.dart';
import 'note_editor_screen.dart'; // We will route to your workspace from here

class NotesDirectoryScreen extends StatefulWidget {
  const NotesDirectoryScreen({super.key});

  @override
  State<NotesDirectoryScreen> createState() => _NotesDirectoryScreenState();
}

class _NotesDirectoryScreenState extends State<NotesDirectoryScreen> {
  // Theme Colors
  static const Color darkCanvas = Color(0xFF1A1918);
  static const darkPanel = Color(0xFF1F1F22);
  static const primaryPurple = Color(0xFFC8BCF6);
  static const textGrey = Color(0xFFC0BFBD);

  // Dummy Data for Presentation
  final List<Map<String, dynamic>> _notes = [
    {'title': 'Account Summary', 'category': 'Business', 'date': '17 May 2026', 'isPinned': true},
    {'title': 'Add Math Formulas', 'category': 'Mathematics', 'date': '15 May 2026', 'isPinned': false},
    {'title': 'Bahasa Melayu Essay', 'category': 'Languages', 'date': '12 May 2026', 'isPinned': false},
    {'title': 'Biology: Cell Structure', 'category': 'Science', 'date': '10 May 2026', 'isPinned': false},
    {'title': 'Chemistry: Periodicity', 'category': 'Science', 'date': '08 May 2026', 'isPinned': false},
  ];

  String _currentSort = 'Last Edited';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: darkCanvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('My Notes', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white),
            onPressed: () {},
          ),
          // The Filter/Sort Menu
          PopupMenuButton<String>(
            icon: const Icon(Icons.filter_list, color: Colors.white),
            color: darkPanel,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (value) {
              setState(() {
                _currentSort = value;
              });
            },
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(value: 'Last Edited', child: Text('Last Edited', style: TextStyle(color: Colors.white))),
              const PopupMenuItem<String>(value: 'Date Created', child: Text('Date Created', style: TextStyle(color: Colors.white))),
              const PopupMenuItem<String>(value: 'Alphabetical (A-Z)', child: Text('Alphabetical (A-Z)', style: TextStyle(color: Colors.white))),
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
                padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 8.0),
                child: Text('Sorted by: $_currentSort', style: TextStyle(color: textGrey.withOpacity(0.6), fontSize: 12)),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: _notes.length,
                  itemBuilder: (context, index) {
                    final note = _notes[index];
                    return _buildNoteCard(note);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      // Floating Action Button to create a new note
      floatingActionButton: FloatingActionButton(
        backgroundColor: primaryPurple,
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (context) => const NoteEditorScreen()));
        },
        child: const Icon(Icons.add, color: darkCanvas),
      ),
    );
  }

  // Helper Widget for the Modern Nexus Note Cards
  Widget _buildNoteCard(Map<String, dynamic> note) {
    return GestureDetector(
      onTap: () {
        // Hyper-fast Instant Cut to the Workspace
        Navigator.push(
          context,
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) => const NoteEditorScreen(),
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: darkPanel,
          borderRadius: BorderRadius.circular(16),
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
            // Left Accent Line for Pinned Notes
            Container(
              width: 4,
              height: 40,
              decoration: BoxDecoration(
                color: note['isPinned'] ? primaryPurple : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 16),
            // Nexus Node Icon
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: darkCanvas,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.account_tree_outlined,
                color: note['isPinned'] ? primaryPurple : textGrey,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            // Text Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(note['title'], style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(note['category'], style: TextStyle(color: primaryPurple.withValues(alpha: 0.8), fontSize: 12, fontWeight: FontWeight.w500)),
                      Text(' • ${note['date']}', style: TextStyle(color: textGrey.withValues(alpha: 0.5), fontSize: 12)),
                    ],
                  ),
                ],
              ),
            ),
            // Pinned indicator
            if (note['isPinned'])
              const Icon(Icons.push_pin_rounded, color: primaryPurple, size: 20),
          ],
        ),
      ),
    );
  }
}