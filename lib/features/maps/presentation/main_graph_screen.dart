import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

enum MainGraphEdgeKind { semantic, fallback }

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
    final taggedNoteIds = <String>{};
    final semanticPairKeys = <String>{};
    final semanticEdges = <MainGraphEdge>[];

    for (final link in noteTagLinks) {
      if (!noteIds.contains(link.noteId) || !tagIds.contains(link.tagId)) {
        continue;
      }
      taggedNoteIds.add(link.noteId);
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

    final untaggedNoteIds = sortedNotes
        .where((note) => !taggedNoteIds.contains(note.id))
        .map((note) => MainGraphNodeIds.note(note.id))
        .toList(growable: false);
    final fallbackEdges = <MainGraphEdge>[];
    for (var i = 1; i < untaggedNoteIds.length; i++) {
      fallbackEdges.add(
        MainGraphEdge(
          sourceNodeId: untaggedNoteIds[i - 1],
          targetNodeId: untaggedNoteIds[i],
          kind: MainGraphEdgeKind.fallback,
        ),
      );
    }

    return [...fallbackEdges, ...semanticEdges];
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
                      radius: node.kind == MainGraphNodeKind.tag
                          ? nodeRadius + 2
                          : nodeRadius,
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
    final textOpacity = isDimmedByTagFilter ? 0.38 : labelOpacity;
    final active = isSelected || isSemanticNeighbor;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onFocus(),
      onPanStart: (_) => onFocus(),
      onTap: onTap,
      onPanUpdate: (d) => onPanUpdate(d.delta),
      child: Opacity(
        opacity: nodeOpacity,
        child: SizedBox(
          width: showLabel ? 186 : radius * 2,
          height: 34,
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
                    colors: isTag
                        ? active
                              ? const [Color(0xFFDAD2FF), Color(0xFF8D7AE8)]
                              : const [Color(0xFFC8BCF6), Color(0xFF7867B9)]
                        : active
                        ? const [Color(0xFFF7F9FC), Color(0xFFA4C7E9)]
                        : const [Color(0xFFE0E4EA), Color(0xFF9AA4B2)],
                  ),
                  border: Border.all(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.9)
                        : active
                        ? (isTag
                                  ? const Color(0xFFC8BCF6)
                                  : const Color(0xFFA4C7E9))
                              .withValues(alpha: 0.58)
                        : Colors.white.withValues(alpha: 0.38),
                    width: active ? 1.3 : 0.9,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:
                          (active
                                  ? (isTag
                                        ? const Color(0xFFC8BCF6)
                                        : const Color(0xFFA4C7E9))
                                  : Colors.white)
                              .withValues(
                                alpha: isSelected
                                    ? 0.3
                                    : isSemanticNeighbor
                                    ? 0.18
                                    : 0.08,
                              ),
                      blurRadius: active ? 20 : 10,
                      spreadRadius: isSelected ? 2 : 0,
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      blurRadius: isSelected ? 14 : 9,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: isTag
                    ? const Icon(
                        Icons.sell_outlined,
                        color: Color(0xFF17151F),
                        size: 12,
                      )
                    : null,
              ),
              if (showLabel) ...[
                const SizedBox(width: 7),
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
                        color: Colors.black.withValues(
                          alpha: isTag
                              ? isSelected
                                    ? 0.42
                                    : 0.26
                              : isSelected
                              ? 0.34
                              : 0.16,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? (isTag
                                        ? const Color(0xFFC8BCF6)
                                        : const Color(0xFFA4C7E9))
                                    .withValues(alpha: 0.38)
                              : isSemanticNeighbor
                              ? (isTag
                                        ? const Color(0xFFC8BCF6)
                                        : const Color(0xFFA4C7E9))
                                    .withValues(alpha: 0.22)
                              : Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: active || isTag
                              ? Colors.white
                              : const Color(0xFFD6DCE5).withValues(alpha: 0.86),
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

    final fallbackPaint = Paint()
      ..color = const Color(0xFFBFC6D4).withValues(alpha: 0.1)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final dimmedFallbackPaint = Paint()
      ..color = const Color(0xFFBFC6D4).withValues(alpha: 0.035)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final selectedFallbackPaint = Paint()
      ..color = const Color(0xFFBFC6D4).withValues(alpha: 0.18)
      ..strokeWidth = 1.25
      ..style = PaintingStyle.stroke;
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
      if (edge.kind == MainGraphEdgeKind.semantic) {
        canvas.drawLine(
          from,
          to,
          isDimmedByTagFilter
              ? dimmedSemanticPaint
              : isSelectedEdge
              ? selectedSemanticPaint
              : semanticPaint,
        );
      } else {
        _drawDashedLine(
          canvas: canvas,
          from: from,
          to: to,
          paint: isDimmedByTagFilter
              ? dimmedFallbackPaint
              : isSelectedEdge
              ? selectedFallbackPaint
              : fallbackPaint,
        );
      }
    }
  }

  void _drawDashedLine({
    required Canvas canvas,
    required Offset from,
    required Offset to,
    required Paint paint,
  }) {
    const dashWidth = 10.0;
    const dashGap = 7.0;
    final delta = to - from;
    final distance = delta.distance;
    if (distance <= 0) return;
    final direction = delta / distance;
    var drawn = 0.0;

    while (drawn < distance) {
      final start = from + direction * drawn;
      final end = from + direction * math.min(drawn + dashWidth, distance);
      canvas.drawLine(start, end, paint);
      drawn += dashWidth + dashGap;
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
