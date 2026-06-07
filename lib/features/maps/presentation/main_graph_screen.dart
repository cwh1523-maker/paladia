import 'package:flutter/material.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

class MainGraphScreen extends StatelessWidget {
  const MainGraphScreen({
    super.key,
    required this.notesStream,
    required this.syncPositions,
    required this.currentScale,
    required this.nodeRadius,
    required this.onNodeDrag,
    required this.onNoteTap,
  });

  final Stream<List<NoteModel>> notesStream;
  final Map<String, Offset> Function(List<NoteModel>) syncPositions;
  final double currentScale;
  final double nodeRadius;
  final void Function(String noteId, Offset delta) onNodeDrag;
  final Future<void> Function(NoteModel note) onNoteTap;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<NoteModel>>(
      stream: notesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView(
            message: 'Loading notes graph...',
            textStyle: TextStyle(color: Colors.white70),
            indicatorColor: Colors.white70,
          );
        }

        if (snapshot.hasError) {
          return const Center(
            child: ErrorView(
              message: 'Failed to load notes graph.',
              messageStyle: TextStyle(color: Colors.white70),
            ),
          );
        }

        final notes = snapshot.data ?? const <NoteModel>[];
        if (notes.isEmpty) {
          return const EmptyState(
            message: 'Create a note to start your graph.',
            icon: Icons.account_tree_outlined,
            textStyle: TextStyle(color: Colors.white54, fontSize: 18),
            iconColor: Colors.white30,
          );
        }

        final positions = syncPositions(notes);
        final showLabels = currentScale >= 0.85;
        final sorted = [...notes]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MainGraphEdgesPainter(
                  noteIds: sorted.map((note) => note.id).toList(),
                  positions: positions,
                ),
              ),
            ),
            ...sorted.map((note) {
              final pos = positions[note.id]!;
              return Positioned(
                left: pos.dx - nodeRadius,
                top: pos.dy - nodeRadius,
                child: _MainGraphNode(
                  title: note.title.trim().isEmpty
                      ? 'Untitled Note'
                      : note.title,
                  radius: nodeRadius,
                  showLabel: showLabels,
                  onPanUpdate: (delta) => onNodeDrag(note.id, delta),
                  onTap: () => onNoteTap(note),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _MainGraphNode extends StatelessWidget {
  const _MainGraphNode({
    required this.title,
    required this.radius,
    required this.showLabel,
    required this.onPanUpdate,
    required this.onTap,
  });

  final String title;
  final double radius;
  final bool showLabel;
  final ValueChanged<Offset> onPanUpdate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onPanUpdate: (d) => onPanUpdate(d.delta),
      child: SizedBox(
        width: showLabel ? 220 : radius * 2,
        height: 36,
        child: Row(
          children: [
            Container(
              width: radius * 2,
              height: radius * 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFF2F0FF), Color(0xFFD7D0F7)],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFC8BCF6).withValues(alpha: 0.2),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
            ),
            if (showLabel) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFE6E1FF),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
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

class _MainGraphEdgesPainter extends CustomPainter {
  const _MainGraphEdgesPainter({
    required this.noteIds,
    required this.positions,
  });

  final List<String> noteIds;
  final Map<String, Offset> positions;

  @override
  void paint(Canvas canvas, Size size) {
    if (noteIds.length < 2) return;

    final paint = Paint()
      ..color = const Color(0xFFC8BCF6).withValues(alpha: 0.22)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    for (var i = 1; i < noteIds.length; i++) {
      final from = positions[noteIds[i - 1]];
      final to = positions[noteIds[i]];
      if (from == null || to == null) continue;
      canvas.drawLine(from, to, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MainGraphEdgesPainter oldDelegate) {
    return oldDelegate.noteIds != noteIds || oldDelegate.positions != positions;
  }
}
