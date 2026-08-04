import 'package:flutter/material.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:nexus/features/maps/presentation/map_canvas_data.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

typedef MapNodeSelected = void Function(MapNodeModel node, MapCanvasData data);

Color _generatedMapNodeAccent(
  AppThemeTokens tokens, {
  required bool isPrimary,
}) {
  return Color.lerp(
    tokens.studio,
    tokens.surface,
    isPrimary ? 0.18 : 0.3,
  )!;
}

class NoteDetailGraphScreen extends StatelessWidget {
  const NoteDetailGraphScreen({
    super.key,
    required this.selectedMapId,
    required this.mapCanvasFuture,
    required this.nodePositions,
    required this.canvasSize,
    this.selectedNodeId,
    required this.onNodeDrag,
    this.onNodeSelected,
  });

  static const double _nodeWidth = 188;
  static const double _nodeHeight = 56;

  final String? selectedMapId;
  final Future<MapCanvasData>? mapCanvasFuture;
  final Map<String, Offset> nodePositions;
  final double canvasSize;
  final String? selectedNodeId;
  final void Function(String nodeId, Offset delta) onNodeDrag;
  final MapNodeSelected? onNodeSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    if (selectedMapId == null) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<MapCanvasData>(
      future: mapCanvasFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return LoadingView(
            message: 'Loading map canvas...',
            textStyle: TextStyle(color: tokens.textSecondary),
            indicatorColor: tokens.studio,
          );
        }
        if (snapshot.hasError) {
          return ErrorView(
            message: 'Failed to load map canvas.',
            messageStyle: TextStyle(color: tokens.textSecondary),
          );
        }
        final data = snapshot.data;
        if (data == null || data.nodes.isEmpty) {
          return EmptyState(
            message: 'This map has no nodes yet.',
            icon: Icons.account_tree_outlined,
            textStyle: TextStyle(color: tokens.textMuted, fontSize: 18),
            iconColor: tokens.textMuted,
          );
        }
        final primaryNodeId = _resolvePrimaryNodeId(data.nodes, data.edges);
        final disableMotion = MediaQuery.of(context).disableAnimations;

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MapEdgesPainter(
                  positions: nodePositions,
                  edges: data.edges,
                  selectedNodeId: selectedNodeId,
                  primaryNodeId: primaryNodeId,
                  accent: tokens.studio,
                  neutral: tokens.borderStrong,
                ),
              ),
            ),
            ...data.nodes.map((node) {
              final pos =
                  nodePositions[node.id] ??
                  Offset(canvasSize / 2, canvasSize / 2);
              return Positioned(
                left: pos.dx - (_nodeWidth / 2),
                top: pos.dy - (_nodeHeight / 2),
                child: _GraphNode(
                  node: node,
                  radius: 16,
                  isSelected: node.id == selectedNodeId,
                  isPrimary: node.id == primaryNodeId,
                  tokens: tokens,
                  disableMotion: disableMotion,
                  onTap: () => onNodeSelected?.call(node, data),
                  onPanUpdate: (delta) => onNodeDrag(node.id, delta),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  String? _resolvePrimaryNodeId(
    List<MapNodeModel> nodes,
    List<MapEdgeModel> edges,
  ) {
    final coreNodes = nodes.where(
      (node) => node.nodeType.toLowerCase() == 'core',
    );
    if (coreNodes.isNotEmpty) {
      return coreNodes.first.id;
    }

    final nodeIds = nodes.map((node) => node.id).toSet();
    final degreeByNode = {for (final node in nodes) node.id: 0};
    for (final edge in edges) {
      if (nodeIds.contains(edge.sourceNodeId)) {
        degreeByNode[edge.sourceNodeId] =
            (degreeByNode[edge.sourceNodeId] ?? 0) + 1;
      }
      if (nodeIds.contains(edge.targetNodeId)) {
        degreeByNode[edge.targetNodeId] =
            (degreeByNode[edge.targetNodeId] ?? 0) + 1;
      }
    }

    final sorted = [...nodes]
      ..sort((a, b) {
        final degreeCompare = (degreeByNode[b.id] ?? 0).compareTo(
          degreeByNode[a.id] ?? 0,
        );
        if (degreeCompare != 0) return degreeCompare;
        return a.label.compareTo(b.label);
      });

    return sorted.isEmpty ? null : sorted.first.id;
  }
}

class _GraphNode extends StatelessWidget {
  const _GraphNode({
    required this.node,
    required this.radius,
    required this.isSelected,
    required this.isPrimary,
    required this.tokens,
    required this.disableMotion,
    required this.onTap,
    required this.onPanUpdate,
  });

  final MapNodeModel node;
  final double radius;
  final bool isSelected;
  final bool isPrimary;
  final AppThemeTokens tokens;
  final bool disableMotion;
  final VoidCallback onTap;
  final ValueChanged<Offset> onPanUpdate;

  @override
  Widget build(BuildContext context) {
    final hasEvidence = node.evidence != null;
    final label = node.label.trim().isEmpty
        ? 'Untitled node'
        : node.label.trim();
    final markerSize = isPrimary ? 40.0 : (radius + 1) * 2;
    final markerColor = isSelected
        ? tokens.studio
        : _generatedMapNodeAccent(tokens, isPrimary: isPrimary);
    final chipAlpha = isSelected
        ? 0.16
        : isPrimary
        ? 0.12
        : 0.08;
    final chipBorderColor = isSelected
        ? tokens.studio
        : isPrimary
        ? tokens.studio.withValues(alpha: 0.54)
        : tokens.borderStrong;

    return Semantics(
      button: true,
      label: 'Open evidence for $label',
      hint: 'Shows saved node evidence and related connection evidence.',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onPanUpdate: (d) => onPanUpdate(d.delta),
        child: SizedBox(
          width: NoteDetailGraphScreen._nodeWidth,
          height: NoteDetailGraphScreen._nodeHeight,
          child: Row(
            children: [
              Container(
                width: markerSize,
                height: markerSize,
                decoration: BoxDecoration(
                  color: markerColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected || isPrimary
                        ? tokens.studio
                        : Colors.transparent,
                    width: 2,
                  ),
                  boxShadow: [
                    if (isSelected)
                      BoxShadow(
                        color: tokens.studio.withValues(
                          alpha: 0.42,
                        ),
                        blurRadius: 14,
                        spreadRadius: 2,
                      ),
                    if (isPrimary && !isSelected)
                      BoxShadow(
                        color: tokens.studio.withValues(
                          alpha: 0.26,
                        ),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                  ],
                ),
                child: Icon(
                  hasEvidence
                      ? Icons.format_quote_rounded
                      : Icons.touch_app_rounded,
                  color: isSelected ? tokens.textInverse : tokens.textPrimary,
                  size: isPrimary ? 17 : 15,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AnimatedContainer(
                  duration: disableMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surface.withValues(
                      alpha: Theme.of(context).brightness == Brightness.dark
                          ? chipAlpha
                          : 0.94,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: chipBorderColor),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontSize: 13,
                            height: 1.18,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.info_outline_rounded,
                        color: hasEvidence
                            ? tokens.studio
                            : tokens.textMuted,
                        size: 14,
                      ),
                    ],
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

class _MapEdgesPainter extends CustomPainter {
  const _MapEdgesPainter({
    required this.positions,
    required this.edges,
    required this.selectedNodeId,
    required this.primaryNodeId,
    required this.accent,
    required this.neutral,
  });

  final Map<String, Offset> positions;
  final List<MapEdgeModel> edges;
  final String? selectedNodeId;
  final String? primaryNodeId;
  final Color accent;
  final Color neutral;

  @override
  void paint(Canvas canvas, Size size) {
    for (final edge in edges) {
      if (_isSelectedEdge(edge) || _isPrimaryEdge(edge)) {
        continue;
      }
      _drawEdge(canvas, edge, emphasis: _EdgeEmphasis.background);
    }

    for (final edge in edges) {
      if (!_isSelectedEdge(edge) && _isPrimaryEdge(edge)) {
        _drawEdge(canvas, edge, emphasis: _EdgeEmphasis.primary);
      }
    }

    for (final edge in edges) {
      if (_isSelectedEdge(edge)) {
        _drawEdge(canvas, edge, emphasis: _EdgeEmphasis.selected);
      }
    }
  }

  void _drawEdge(
    Canvas canvas,
    MapEdgeModel edge, {
    required _EdgeEmphasis emphasis,
  }) {
    final source = positions[edge.sourceNodeId];
    final target = positions[edge.targetNodeId];
    if (source == null || target == null) return;

    final hasSelection = selectedNodeId != null;
    final paint = Paint()
      ..color = switch (emphasis) {
        _EdgeEmphasis.selected => accent.withValues(
          alpha: 0.86,
        ),
        _EdgeEmphasis.primary => accent.withValues(
          alpha: hasSelection ? 0.22 : 0.42,
        ),
        _EdgeEmphasis.background => neutral.withValues(
          alpha: hasSelection ? 0.12 : 0.24,
        ),
      }
      ..strokeWidth = switch (emphasis) {
        _EdgeEmphasis.selected => 2.4,
        _EdgeEmphasis.primary => 1.6,
        _EdgeEmphasis.background => 1.0,
      }
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawLine(source, target, paint);
  }

  bool _isSelectedEdge(MapEdgeModel edge) {
    final selected = selectedNodeId;
    if (selected == null) {
      return false;
    }
    return edge.sourceNodeId == selected || edge.targetNodeId == selected;
  }

  bool _isPrimaryEdge(MapEdgeModel edge) {
    final primary = primaryNodeId;
    if (primary == null) {
      return false;
    }
    return edge.sourceNodeId == primary || edge.targetNodeId == primary;
  }

  @override
  bool shouldRepaint(covariant _MapEdgesPainter oldDelegate) {
    return oldDelegate.positions != positions ||
        oldDelegate.edges != edges ||
        oldDelegate.selectedNodeId != selectedNodeId ||
        oldDelegate.primaryNodeId != primaryNodeId ||
        oldDelegate.accent != accent ||
        oldDelegate.neutral != neutral;
  }
}

enum _EdgeEmphasis { background, primary, selected }
