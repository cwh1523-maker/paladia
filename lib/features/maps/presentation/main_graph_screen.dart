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
    required this.selectedNoteId,
    required this.onNodeFocus,
    required this.onNodeDrag,
    required this.onNoteTap,
  });

  final Stream<List<NoteModel>> notesStream;
  final Map<String, Offset> Function(List<NoteModel>) syncPositions;
  final double currentScale;
  final double nodeRadius;
  final String? selectedNoteId;
  final void Function(String noteId) onNodeFocus;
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
        final viewport = MediaQuery.sizeOf(context);
        final screenFactor = (viewport.width / 420).clamp(0.68, 1.0);
        final labelOpacity = (((currentScale * screenFactor) - 0.42) / 0.58)
            .clamp(0.0, 1.0)
            .toDouble();
        final showLabels = labelOpacity > 0.05;
        final sorted = [...notes]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MainGraphEdgesPainter(
                  noteIds: sorted.map((note) => note.id).toList(),
                  positions: positions,
                  selectedNoteId: selectedNoteId,
                ),
              ),
            ),
            ...sorted.map((note) {
              final pos = positions[note.id]!;
              final isSelected = note.id == selectedNoteId;
              final effectiveLabelOpacity = isSelected
                  ? 1.0
                  : currentScale >= 1.18 && labelOpacity < 0.78
                  ? 0.78
                  : labelOpacity;
              return Positioned(
                left: pos.dx - nodeRadius,
                top: pos.dy - nodeRadius,
                child: _MainGraphNode(
                  title: note.title.trim().isEmpty
                      ? 'Untitled Note'
                      : note.title,
                  radius: nodeRadius,
                  isSelected: isSelected,
                  showLabel: showLabels,
                  labelOpacity: effectiveLabelOpacity,
                  onFocus: () => onNodeFocus(note.id),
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
    required this.isSelected,
    required this.showLabel,
    required this.labelOpacity,
    required this.onFocus,
    required this.onPanUpdate,
    required this.onTap,
  });

  final String title;
  final double radius;
  final bool isSelected;
  final bool showLabel;
  final double labelOpacity;
  final VoidCallback onFocus;
  final ValueChanged<Offset> onPanUpdate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onFocus(),
      onPanStart: (_) => onFocus(),
      onTap: onTap,
      onPanUpdate: (d) => onPanUpdate(d.delta),
      child: SizedBox(
        width: showLabel ? 174 : radius * 2,
        height: 32,
        child: Row(
          children: [
            Container(
              width: radius * 2,
              height: radius * 2,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isSelected
                      ? const [Color(0xFFF7F9FC), Color(0xFFA4C7E9)]
                      : const [Color(0xFFE0E4EA), Color(0xFF9AA4B2)],
                ),
                border: Border.all(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.88)
                      : Colors.white.withValues(alpha: 0.38),
                  width: isSelected ? 1.35 : 0.9,
                ),
                boxShadow: [
                  BoxShadow(
                    color: (isSelected ? const Color(0xFFA4C7E9) : Colors.white)
                        .withValues(alpha: isSelected ? 0.28 : 0.08),
                    blurRadius: isSelected ? 22 : 10,
                    spreadRadius: isSelected ? 2 : 0,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: isSelected ? 14 : 9,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
            ),
            if (showLabel) ...[
              const SizedBox(width: 7),
              Expanded(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: labelOpacity,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(
                        alpha: isSelected ? 0.34 : 0.16,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFFA4C7E9).withValues(alpha: 0.36)
                            : Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSelected
                            ? Colors.white
                            : const Color(0xFFD6DCE5).withValues(alpha: 0.86),
                        fontSize: isSelected ? 12 : 11.5,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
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
    required this.selectedNoteId,
  });

  final List<String> noteIds;
  final Map<String, Offset> positions;
  final String? selectedNoteId;

  @override
  void paint(Canvas canvas, Size size) {
    if (noteIds.length < 2) return;

    final neutralPaint = Paint()
      ..color = const Color(0xFFBFC6D4).withValues(alpha: 0.13)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final selectedPaint = Paint()
      ..color = const Color(0xFFA4C7E9).withValues(alpha: 0.34)
      ..strokeWidth = 1.45
      ..style = PaintingStyle.stroke;

    for (var i = 1; i < noteIds.length; i++) {
      final fromId = noteIds[i - 1];
      final toId = noteIds[i];
      final from = positions[fromId];
      final to = positions[toId];
      if (from == null || to == null) continue;
      final paint =
          selectedNoteId != null &&
              (fromId == selectedNoteId || toId == selectedNoteId)
          ? selectedPaint
          : neutralPaint;
      canvas.drawLine(from, to, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MainGraphEdgesPainter oldDelegate) {
    return oldDelegate.noteIds != noteIds ||
        oldDelegate.positions != positions ||
        oldDelegate.selectedNoteId != selectedNoteId;
  }
}
