import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/tags/data/tag_color.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

enum MainGraphEdgeKind { semantic }

enum MainGraphNodeKind { note, tag }

enum MainGraphTagFilterMode { any, all }

class MainGraphNodeIds {
  const MainGraphNodeIds._();

  static String note(String noteId) => 'note:$noteId';
  static String tag(String tagId) => 'tag:$tagId';
}

class MainGraphNodeData {
  MainGraphNodeData.note(NoteModel sourceNote)
    : tag = null,
      tagColorKey = null,
      note = sourceNote,
      kind = MainGraphNodeKind.note,
      id = MainGraphNodeIds.note(sourceNote.id),
      title = sourceNote.title;

  MainGraphNodeData.tag(TagModel sourceTag)
    : note = null,
      tagColorKey = sourceTag.colorKey,
      tag = sourceTag,
      kind = MainGraphNodeKind.tag,
      id = MainGraphNodeIds.tag(sourceTag.id),
      title = sourceTag.name;

  final String id;
  final String title;
  final MainGraphNodeKind kind;
  final NoteModel? note;
  final TagModel? tag;
  final String? tagColorKey;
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
    MainGraphTagFilterMode mode = MainGraphTagFilterMode.any,
  }) {
    if (tagIds.isEmpty) return const <String>{};
    final nodeIds = tagIds.map(MainGraphNodeIds.tag).toSet();
    final tagsByNoteId = <String, Set<String>>{};

    for (final link in noteTagLinks) {
      if (!tagIds.contains(link.tagId)) {
        continue;
      }
      tagsByNoteId
          .putIfAbsent(link.noteId, () => <String>{})
          .add(link.tagId);
    }

    for (final entry in tagsByNoteId.entries) {
      final matches = mode == MainGraphTagFilterMode.all
          ? entry.value.containsAll(tagIds)
          : entry.value.isNotEmpty;
      if (matches) {
        nodeIds.add(MainGraphNodeIds.note(entry.key));
      }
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
    this.activeTagFilterMode = MainGraphTagFilterMode.any,
    this.showOneNoteHint = false,
    required this.onNodeFocus,
    required this.onNodeDrag,
    required this.onNoteTap,
    required this.onTagTap,
    required this.onCreateNote,
    required this.onDismissOneNoteHint,
    required this.onEmptyGraphObserved,
  });

  final Stream<List<NoteModel>> notesStream;
  final Future<List<TagModel>> tagsFuture;
  final Future<List<NoteTagLinkModel>> noteTagLinksFuture;
  final Map<String, Offset> Function(List<MainGraphNodeData>) syncPositions;
  final double currentScale;
  final double nodeRadius;
  final String? selectedNodeId;
  final Set<String> activeTagIds;
  final MainGraphTagFilterMode activeTagFilterMode;
  final bool showOneNoteHint;
  final void Function(String nodeId) onNodeFocus;
  final void Function(String nodeId, Offset delta) onNodeDrag;
  final Future<void> Function(NoteModel note) onNoteTap;
  final void Function(TagModel tag) onTagTap;
  final VoidCallback onCreateNote;
  final VoidCallback onDismissOneNoteHint;
  final VoidCallback onEmptyGraphObserved;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return StreamBuilder<List<NoteModel>>(
      stream: notesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return LoadingView(
            message: 'Loading notes graph...',
            textStyle: TextStyle(color: tokens.textSecondary),
            indicatorColor: tokens.brand,
          );
        }

        if (snapshot.hasError) {
          return Center(
            child: ErrorView(
              message: 'Failed to load notes graph.',
              messageStyle: TextStyle(color: tokens.textSecondary),
            ),
          );
        }

        final notes = snapshot.data ?? const <NoteModel>[];
        if (notes.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            onEmptyGraphObserved();
          });
          return _MainGraphEmptyState(
            onCreateNote: onCreateNote,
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
              mode: activeTagFilterMode,
            );
            final hasActiveTagFilter = activeTagIds.isNotEmpty;
            final shouldShowOneNoteHint = showOneNoteHint && notes.length == 1;
            final tagColorsByNodeId = <String, Color>{
              for (final node in graphNodes)
                if (node.kind == MainGraphNodeKind.tag)
                  node.id: TagColors.resolve(
                    tagId: node.id,
                    colorKey: node.tagColorKey,
                  ).color,
            };

            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _MainGraphEdgesPainter(
                      tokens: context.nexusTokens,
                      edges: edges,
                      positions: positions,
                      selectedNodeId: selectedNodeId,
                      activeTagNodeIds: activeTagNodeIds,
                      hasActiveTagFilter: hasActiveTagFilter,
                      tagColorsByNodeId: tagColorsByNodeId,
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
                      tagColor: node.kind == MainGraphNodeKind.tag
                          ? TagColors.resolve(
                              tagId: node.id,
                              colorKey: node.tagColorKey,
                            ).color
                          : null,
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
                if (shouldShowOneNoteHint)
                  Positioned(
                    left: 24,
                    top: 150,
                    child: _MainGraphHintBubble(
                      onDismiss: onDismissOneNoteHint,
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _MainGraphEmptyState extends StatelessWidget {
  const _MainGraphEmptyState({required this.onCreateNote});

  final VoidCallback onCreateNote;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final viewport = MediaQuery.sizeOf(context);
    final width = (viewport.width - 48).clamp(260.0, 380.0).toDouble();
    final left = math.max(24.0, (viewport.width - width) / 2);
    final top = math.max(150.0, viewport.height * 0.34);

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: width,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.canvas.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: tokens.border.withValues(alpha: 0.7),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 28,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.source.withValues(alpha: 0.12),
                      border: Border.all(
                        color: tokens.source.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Icon(
                      Icons.account_tree_outlined,
                      color: tokens.source,
                      size: 20,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'No notes yet',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Create a note and it will appear in this graph space.',
                    style: TextStyle(
                      color: tokens.textSecondary.withValues(alpha: 0.76),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: onCreateNote,
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.source,
                      foregroundColor: tokens.textInverse,
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text(
                      'Create note',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MainGraphHintBubble extends StatelessWidget {
  const _MainGraphHintBubble({required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final viewport = MediaQuery.sizeOf(context);
    final width = (viewport.width - 48).clamp(260.0, 320.0).toDouble();

    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.surfaceRaised.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: tokens.source.withValues(alpha: 0.26),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.32),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'One note added',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Add tags like [[exam]] or create another note to see connections form.',
                      style: TextStyle(
                        color: tokens.textSecondary.withValues(alpha: 0.82),
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 34,
                height: 34,
                child: IconButton(
                  tooltip: 'Dismiss graph hint',
                  onPressed: onDismiss,
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.close_rounded,
                    color: tokens.textSecondary.withValues(alpha: 0.82),
                    size: 18,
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

class _MainGraphNode extends StatelessWidget {
  const _MainGraphNode({
    required this.title,
    required this.kind,
    required this.tagColor,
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
  final Color? tagColor;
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
    final tokens = context.nexusTokens;
    final isTag = kind == MainGraphNodeKind.tag;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final nodeOpacity = isDimmedByTagFilter ? 0.2 : 1.0;
    final textOpacity = isDimmedByTagFilter ? 0.24 : labelOpacity;
    final active = isSelected || isSemanticNeighbor;
    final notePrimary = isLight ? tokens.brand : tokens.textSecondary;
    final noteSecondary = isLight
        ? tokens.brand.withValues(alpha: 0.78)
        : tokens.borderStrong;
    final noteSurface = isLight ? tokens.surfaceStrong : tokens.surface;
    final tagPrimary = isLight
        ? Color.lerp(tagColor ?? tokens.source, tokens.textPrimary, 0.26)!
        : tagColor ?? tokens.source;
    final tagSecondary = Color.lerp(tagPrimary, Colors.white, 0.2)!;
    final tagText = Color.lerp(tagPrimary, tokens.textPrimary, 0.28)!;
    final tagSurface = Color.alphaBlend(
      tagPrimary.withValues(alpha: 0.48),
      tokens.surfaceRaised,
    );
    final accent = isTag ? tagPrimary : notePrimary;
    final secondaryAccent = isTag ? tagSecondary : noteSecondary;
    final nodeSurface = isTag ? tagSurface : noteSurface;
    final borderAlpha = isSelected
        ? 0.95
        : isSemanticNeighbor
        ? 0.74
        : isTag
        ? 0.7
        : isLight
        ? 0.82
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
                    color: nodeSurface.withValues(
                      alpha: isTag || isLight ? 0.98 : active ? 0.96 : 0.84,
                    ),
                    border: Border.all(
                      color: accent.withValues(
                        alpha: isSelected ? 1 : borderAlpha,
                      ),
                      width: isSelected
                          ? 2.4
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
                              ? 0.52
                              : isSemanticNeighbor
                              ? 0.24
                              : isTag
                              ? 0.14
                              : 0.1,
                        ),
                        blurRadius: active || isTag ? 20 : 12,
                        spreadRadius: isSelected ? 2.5 : 0,
                      ),
                      BoxShadow(
                        color: isLight
                            ? tokens.brand.withValues(alpha: 0.16)
                            : Colors.black.withValues(alpha: 0.34),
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
                          color: isTag
                              ? Color.alphaBlend(
                                  tagPrimary.withValues(
                                    alpha: isSelected ? 0.24 : 0.16,
                                  ),
                                  tokens.canvas,
                                )
                              : isLight
                              ? tokens.surfaceRaised.withValues(alpha: 0.94)
                              : tokens.canvas.withValues(
                                  alpha: isSelected ? 0.68 : 0.5,
                                ),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: active || isTag
                                ? accent.withValues(alpha: active ? 0.72 : 0.48)
                                : tokens.borderStrong.withValues(
                                    alpha: isLight ? 0.82 : 0.7,
                                  ),
                          ),
                        ),
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isTag
                                ? tagText
                                : active
                                ? tokens.textPrimary
                                : isLight
                                ? tokens.textPrimary.withValues(alpha: 0.9)
                                : tokens.textSecondary,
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
    required this.tokens,
    required this.edges,
    required this.positions,
    required this.selectedNodeId,
    required this.activeTagNodeIds,
    required this.hasActiveTagFilter,
    required this.tagColorsByNodeId,
  });

  final AppThemeTokens tokens;
  final List<MainGraphEdge> edges;
  final Map<String, Offset> positions;
  final String? selectedNodeId;
  final Set<String> activeTagNodeIds;
  final bool hasActiveTagFilter;
  final Map<String, Color> tagColorsByNodeId;

  @override
  void paint(Canvas canvas, Size size) {
    if (edges.isEmpty) return;

    final activeFilterPaint = Paint()
      ..color = tokens.source.withValues(alpha: 0.68)
      ..strokeWidth = 2.7
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final sortedEdges = [...edges]
      ..sort((a, b) => a.kind.index.compareTo(b.kind.index));

    for (final edge in sortedEdges) {
      final from = positions[edge.sourceNodeId];
      final to = positions[edge.targetNodeId];
      if (from == null || to == null) continue;
      final tagColor =
          tagColorsByNodeId[edge.sourceNodeId] ??
          tagColorsByNodeId[edge.targetNodeId] ??
          tokens.textSecondary;
      final edgeColor = tokens.canvas.computeLuminance() > 0.5
          ? Color.lerp(tagColor, tokens.textPrimary, 0.3)!
          : tagColor;
      final isSelectedEdge =
          selectedNodeId != null && edge.contains(selectedNodeId!);
      final isDimmedByTagFilter =
          hasActiveTagFilter &&
          (!activeTagNodeIds.contains(edge.sourceNodeId) ||
              !activeTagNodeIds.contains(edge.targetNodeId));
      final isActiveFilterEdge =
          hasActiveTagFilter &&
          activeTagNodeIds.contains(edge.sourceNodeId) &&
          activeTagNodeIds.contains(edge.targetNodeId);
      final paint = Paint()
        ..color = isDimmedByTagFilter
            ? edgeColor.withValues(alpha: 0.16)
            : isSelectedEdge
            ? edgeColor.withValues(alpha: 0.96)
            : isActiveFilterEdge
            ? activeFilterPaint.color
            : edgeColor.withValues(alpha: 0.7)
        ..strokeWidth = isDimmedByTagFilter
            ? 1.0
            : isSelectedEdge
            ? 3.2
            : isActiveFilterEdge
            ? activeFilterPaint.strokeWidth
            : 2.15
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(from, to, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MainGraphEdgesPainter oldDelegate) {
    return oldDelegate.edges != edges ||
        oldDelegate.positions != positions ||
        oldDelegate.selectedNodeId != selectedNodeId ||
        oldDelegate.activeTagNodeIds != activeTagNodeIds ||
        oldDelegate.hasActiveTagFilter != hasActiveTagFilter ||
        oldDelegate.tagColorsByNodeId != tagColorsByNodeId ||
        oldDelegate.tokens != tokens;
  }
}
