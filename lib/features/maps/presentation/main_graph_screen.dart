import 'package:flutter/material.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

enum MainGraphEdgeKind { semantic }

enum MainGraphNodeKind { note, tag }

class MainGraphNodeIds {
  const MainGraphNodeIds._();

  static String note(String noteId) => 'note:$noteId';
  static String tag(String tagId) => 'tag:$tagId';
}

class MainGraphNodeData {
  MainGraphNodeData.note(NoteModel sourceNote)
    : tag = null,
      note = sourceNote,
      kind = MainGraphNodeKind.note,
      id = MainGraphNodeIds.note(sourceNote.id),
      title = sourceNote.title;

  MainGraphNodeData.tag(TagModel sourceTag)
    : note = null,
      tag = sourceTag,
      kind = MainGraphNodeKind.tag,
      id = MainGraphNodeIds.tag(sourceTag.id),
      title = sourceTag.name;

  final String id;
  final String title;
  final MainGraphNodeKind kind;
  final NoteModel? note;
  final TagModel? tag;
}

class MainGraphEdge {
  const MainGraphEdge({
    required this.sourceNodeId,
    required this.targetNodeId,
    required this.kind,
  });

  final String sourceNodeId;
  final String targetNodeId;
  final MainGraphEdgeKind kind;

  bool contains(String nodeId) {
    return sourceNodeId == nodeId || targetNodeId == nodeId;
  }

  String? neighborOf(String nodeId) {
    if (sourceNodeId == nodeId) return targetNodeId;
    if (targetNodeId == nodeId) return sourceNodeId;
    return null;
  }

  @override
  bool operator ==(Object other) {
    return other is MainGraphEdge &&
        other.sourceNodeId == sourceNodeId &&
        other.targetNodeId == targetNodeId &&
        other.kind == kind;
  }

  @override
  int get hashCode => Object.hash(sourceNodeId, targetNodeId, kind);
}

class MainGraphEdgeBuilder {
  const MainGraphEdgeBuilder._();

  static List<MainGraphNodeData> nodes({
    required List<NoteModel> notes,
    required List<TagModel> tags,
    required List<NoteTagLinkModel> noteTagLinks,
  }) {
    final noteIds = notes.map((note) => note.id).toSet();
    final linkedTagIds = noteTagLinks
        .where((link) => noteIds.contains(link.noteId))
        .map((link) => link.tagId)
        .toSet();
    final sortedTags =
        tags.where((tag) => linkedTagIds.contains(tag.id)).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    final sortedNotes = [...notes]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    return [
      ...sortedTags.map(MainGraphNodeData.tag),
      ...sortedNotes.map(MainGraphNodeData.note),
    ];
  }

  static List<MainGraphEdge> build({
    required List<NoteModel> notes,
    required List<TagModel> tags,
    required List<NoteTagLinkModel> noteTagLinks,
  }) {
    if (notes.isEmpty) return const <MainGraphEdge>[];

    final sortedNotes = [...notes]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final noteIds = sortedNotes.map((note) => note.id).toSet();
    final tagIds = tags.map((tag) => tag.id).toSet();
    final semanticPairKeys = <String>{};
    final semanticEdges = <MainGraphEdge>[];

    for (final link in noteTagLinks) {
      if (!noteIds.contains(link.noteId) || !tagIds.contains(link.tagId)) {
        continue;
      }
      final sourceId = MainGraphNodeIds.tag(link.tagId);
      final targetId = MainGraphNodeIds.note(link.noteId);
      final key = _pairKey(sourceId, targetId);
      if (!semanticPairKeys.add(key)) continue;
      semanticEdges.add(
        MainGraphEdge(
          sourceNodeId: sourceId,
          targetNodeId: targetId,
          kind: MainGraphEdgeKind.semantic,
        ),
      );
    }

    return semanticEdges;
  }

  static Set<String> semanticNeighborIds({
    required List<MainGraphEdge> edges,
    required String? selectedNodeId,
  }) {
    if (selectedNodeId == null) return const <String>{};
    return edges
        .where((edge) => edge.kind == MainGraphEdgeKind.semantic)
        .map((edge) => edge.neighborOf(selectedNodeId))
        .whereType<String>()
        .toSet();
  }

  static Set<String> nodeIdsForTags({
    required List<NoteTagLinkModel> noteTagLinks,
    required Set<String> tagIds,
  }) {
    if (tagIds.isEmpty) return const <String>{};
    final nodeIds = <String>{};
    for (final link in noteTagLinks) {
      if (!tagIds.contains(link.tagId)) continue;
      nodeIds.add(MainGraphNodeIds.tag(link.tagId));
      nodeIds.add(MainGraphNodeIds.note(link.noteId));
    }
    return nodeIds;
  }

  static String _pairKey(String first, String second) {
    return first.compareTo(second) <= 0 ? '$first::$second' : '$second::$first';
  }
}

class MainGraphScreen extends StatelessWidget {
  const MainGraphScreen({
    super.key,
    required this.notesStream,
    required this.tagsFuture,
    required this.noteTagLinksFuture,
    required this.syncPositions,
    required this.currentScale,
    required this.nodeRadius,
    required this.selectedNodeId,
    this.activeTagIds = const <String>{},
    required this.onNodeFocus,
    required this.onNodeDrag,
    required this.onNoteTap,
    required this.onTagTap,
  });

  final Stream<List<NoteModel>> notesStream;
  final Future<List<TagModel>> tagsFuture;
  final Future<List<NoteTagLinkModel>> noteTagLinksFuture;
  final Map<String, Offset> Function(List<MainGraphNodeData>) syncPositions;
  final double currentScale;
  final double nodeRadius;
  final String? selectedNodeId;
  final Set<String> activeTagIds;
  final void Function(String nodeId) onNodeFocus;
  final void Function(String nodeId, Offset delta) onNodeDrag;
  final Future<void> Function(NoteModel note) onNoteTap;
  final void Function(TagModel tag) onTagTap;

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

        final viewport = MediaQuery.sizeOf(context);
        final screenFactor = (viewport.width / 420).clamp(0.68, 1.0);
        final labelOpacity = (((currentScale * screenFactor) - 0.42) / 0.58)
            .clamp(0.0, 1.0)
            .toDouble();
        final showLabels = labelOpacity > 0.05;

        return FutureBuilder<List<Object>>(
          future: Future.wait<Object>([tagsFuture, noteTagLinksFuture]),
          builder: (context, tagSnapshot) {
            final tagData = tagSnapshot.data;
            final tags = tagData == null
                ? const <TagModel>[]
                : tagData[0] as List<TagModel>;
            final noteTagLinks = tagData == null
                ? const <NoteTagLinkModel>[]
                : tagData[1] as List<NoteTagLinkModel>;
            final graphNodes = MainGraphEdgeBuilder.nodes(
              notes: notes,
              tags: tags,
              noteTagLinks: noteTagLinks,
            );
            final positions = syncPositions(graphNodes);
            final edges = MainGraphEdgeBuilder.build(
              notes: notes,
              tags: tags,
              noteTagLinks: noteTagLinks,
            );
            final semanticNeighborIds =
                MainGraphEdgeBuilder.semanticNeighborIds(
                  edges: edges,
                  selectedNodeId: selectedNodeId,
                );
            final activeTagNodeIds = MainGraphEdgeBuilder.nodeIdsForTags(
              noteTagLinks: noteTagLinks,
              tagIds: activeTagIds,
            );
            final hasActiveTagFilter = activeTagIds.isNotEmpty;

            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _MainGraphEdgesPainter(
                      edges: edges,
                      positions: positions,
                      selectedNodeId: selectedNodeId,
                      activeTagNodeIds: activeTagNodeIds,
                      hasActiveTagFilter: hasActiveTagFilter,
                    ),
                  ),
                ),
                ...graphNodes.map((node) {
                  final pos = positions[node.id]!;
                  final isSelected = node.id == selectedNodeId;
                  final isSemanticNeighbor = semanticNeighborIds.contains(
                    node.id,
                  );
                  final isDimmedByTagFilter =
                      hasActiveTagFilter && !activeTagNodeIds.contains(node.id);
                  final effectiveLabelOpacity = isSelected
                      ? 1.0
                      : currentScale >= 1.18 && labelOpacity < 0.78
                      ? 0.78
                      : labelOpacity;
                  return Positioned(
                    left: pos.dx - nodeRadius,
                    top: pos.dy - nodeRadius,
                    child: _MainGraphNode(
                      title: node.title.trim().isEmpty
                          ? node.kind == MainGraphNodeKind.tag
                                ? 'Untitled Tag'
                                : 'Untitled Note'
                          : node.title,
                      kind: node.kind,
                      radius: nodeRadius,
                      isSelected: isSelected,
                      isSemanticNeighbor: isSemanticNeighbor,
                      isDimmedByTagFilter: isDimmedByTagFilter,
                      showLabel:
                          showLabels || node.kind == MainGraphNodeKind.tag,
                      labelOpacity: effectiveLabelOpacity,
                      onFocus: () => onNodeFocus(node.id),
                      onPanUpdate: (delta) => onNodeDrag(node.id, delta),
                      onTap: () {
                        if (node.note != null) {
                          onNoteTap(node.note!);
                          return;
                        }
                        if (node.tag != null) {
                          onTagTap(node.tag!);
                        }
                      },
                    ),
                  );
                }),
              ],
            );
          },
        );
      },
    );
  }
}

class _MainGraphNode extends StatelessWidget {
  const _MainGraphNode({
    required this.title,
    required this.kind,
    required this.radius,
    required this.isSelected,
    required this.isSemanticNeighbor,
    required this.isDimmedByTagFilter,
    required this.showLabel,
    required this.labelOpacity,
    required this.onFocus,
    required this.onPanUpdate,
    required this.onTap,
  });

  final String title;
  final MainGraphNodeKind kind;
  final double radius;
  final bool isSelected;
  final bool isSemanticNeighbor;
  final bool isDimmedByTagFilter;
  final bool showLabel;
  final double labelOpacity;
  final VoidCallback onFocus;
  final ValueChanged<Offset> onPanUpdate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isTag = kind == MainGraphNodeKind.tag;
    final nodeOpacity = isDimmedByTagFilter ? 0.28 : 1.0;
    final textOpacity = isDimmedByTagFilter ? 0.32 : labelOpacity;
    final active = isSelected || isSemanticNeighbor;
    const notePrimary = Color(0xFF45B1E8);
    const noteSecondary = Color(0xFF468FEA);
    const noteSurface = Color(0xFF102235);
    const tagPrimary = Color(0xFFE23D6F);
    const tagSecondary = Color(0xFFB21F4A);
    const tagSurface = Color(0xFF2A0D1A);
    final accent = isTag ? tagPrimary : notePrimary;
    final secondaryAccent = isTag ? tagSecondary : noteSecondary;
    final nodeSurface = isTag ? tagSurface : noteSurface;
    final borderAlpha = isSelected
        ? 0.95
        : isSemanticNeighbor
        ? 0.74
        : isTag
        ? 0.7
        : 0.58;

    return Semantics(
      button: true,
      label: '${isTag ? 'Tag' : 'Note'} node, $title',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onFocus(),
        onPanStart: (_) => onFocus(),
        onTap: onTap,
        onPanUpdate: (d) => onPanUpdate(d.delta),
        child: Opacity(
          opacity: nodeOpacity,
          child: SizedBox(
            width: showLabel ? 188 : radius * 2,
            height: 36,
            child: Row(
              children: [
                Container(
                  width: radius * 2,
                  height: radius * 2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: nodeSurface.withValues(alpha: active ? 0.96 : 0.84),
                    border: Border.all(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.94)
                          : accent.withValues(alpha: borderAlpha),
                      width: isSelected
                          ? 2
                          : isTag
                          ? 1.9
                          : active
                          ? 1.55
                          : 1.15,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(
                          alpha: isSelected
                              ? 0.38
                              : isSemanticNeighbor
                              ? 0.24
                              : isTag
                              ? 0.14
                              : 0.1,
                        ),
                        blurRadius: active || isTag ? 18 : 12,
                        spreadRadius: isSelected ? 2 : 0,
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.34),
                        blurRadius: isSelected ? 14 : 9,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Container(
                      width: isTag ? radius * 0.82 : radius * 0.7,
                      height: isTag ? radius * 0.82 : radius * 0.7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: active ? accent : secondaryAccent,
                      ),
                    ),
                  ),
                ),
                if (showLabel) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: textOpacity,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF05080D,
                          ).withValues(alpha: isSelected ? 0.58 : 0.38),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: active || isTag
                                ? accent.withValues(alpha: active ? 0.36 : 0.2)
                                : Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: active
                                ? Colors.white
                                : isTag
                                ? const Color(0xFFFFD4DF)
                                : const Color(
                                    0xFFDDF6FF,
                                  ).withValues(alpha: 0.9),
                            fontSize: isTag || isSelected ? 12 : 11.5,
                            fontWeight: active || isTag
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
        ),
      ),
    );
  }
}

class _MainGraphEdgesPainter extends CustomPainter {
  const _MainGraphEdgesPainter({
    required this.edges,
    required this.positions,
    required this.selectedNodeId,
    required this.activeTagNodeIds,
    required this.hasActiveTagFilter,
  });

  final List<MainGraphEdge> edges;
  final Map<String, Offset> positions;
  final String? selectedNodeId;
  final Set<String> activeTagNodeIds;
  final bool hasActiveTagFilter;

  @override
  void paint(Canvas canvas, Size size) {
    if (edges.isEmpty) return;

    final semanticPaint = Paint()
      ..color = const Color(0xFFC8BCF6).withValues(alpha: 0.3)
      ..strokeWidth = 1.75
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final dimmedSemanticPaint = Paint()
      ..color = const Color(0xFFC8BCF6).withValues(alpha: 0.08)
      ..strokeWidth = 1.15
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final selectedSemanticPaint = Paint()
      ..color = const Color(0xFFE9E3FF).withValues(alpha: 0.58)
      ..strokeWidth = 2.35
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final sortedEdges = [...edges]
      ..sort((a, b) => a.kind.index.compareTo(b.kind.index));

    for (final edge in sortedEdges) {
      final from = positions[edge.sourceNodeId];
      final to = positions[edge.targetNodeId];
      if (from == null || to == null) continue;
      final isSelectedEdge =
          selectedNodeId != null && edge.contains(selectedNodeId!);
      final isDimmedByTagFilter =
          hasActiveTagFilter &&
          (!activeTagNodeIds.contains(edge.sourceNodeId) ||
              !activeTagNodeIds.contains(edge.targetNodeId));
      canvas.drawLine(
        from,
        to,
        isDimmedByTagFilter
            ? dimmedSemanticPaint
            : isSelectedEdge
            ? selectedSemanticPaint
            : semanticPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MainGraphEdgesPainter oldDelegate) {
    return oldDelegate.edges != edges ||
        oldDelegate.positions != positions ||
        oldDelegate.selectedNodeId != selectedNodeId ||
        oldDelegate.activeTagNodeIds != activeTagNodeIds ||
        oldDelegate.hasActiveTagFilter != hasActiveTagFilter;
  }
}
