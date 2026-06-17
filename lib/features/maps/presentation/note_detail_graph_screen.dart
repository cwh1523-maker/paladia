import 'package:flutter/material.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:nexus/features/maps/presentation/map_canvas_data.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

typedef MapNodeSelected = void Function(MapNodeModel node, MapCanvasData data);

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
    if (selectedMapId == null) {
      return const SizedBox.shrink();
    }

    return FutureBuilder<MapCanvasData>(
      future: mapCanvasFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView(
            message: 'Loading map canvas...',
            textStyle: TextStyle(color: Colors.white70),
            indicatorColor: Colors.white70,
          );
        }
        if (snapshot.hasError) {
          return const ErrorView(
            message: 'Failed to load map canvas.',
            messageStyle: TextStyle(color: Colors.white70),
          );
        }
        final data = snapshot.data;
        if (data == null || data.nodes.isEmpty) {
          return const EmptyState(
            message: 'This map has no nodes yet.',
            icon: Icons.account_tree_outlined,
            textStyle: TextStyle(color: Colors.white54, fontSize: 18),
            iconColor: Colors.white30,
          );
        }

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MapEdgesPainter(
                  positions: nodePositions,
                  edges: data.edges,
                  selectedNodeId: selectedNodeId,
                ),
              ),
            ),
            ...data.nodes.map((node) {
              final pos = nodePositions[node.id] ?? Offset(canvasSize / 2, canvasSize / 2);
              return Positioned(
                left: pos.dx - (_nodeWidth / 2),
                top: pos.dy - (_nodeHeight / 2),
                child: _GraphNode(
                  node: node,
                  radius: 16,
                  isSelected: node.id == selectedNodeId,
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
}

class _GraphNode extends StatelessWidget {
  const _GraphNode({
    required this.node,
    required this.radius,
    required this.isSelected,
    required this.onTap,
    required this.onPanUpdate,
  });

  final MapNodeModel node;
  final double radius;
  final bool isSelected;
  final VoidCallback onTap;
  final ValueChanged<Offset> onPanUpdate;

  @override
  Widget build(BuildContext context) {
    final hasEvidence = node.evidence != null;
    final label = node.label.trim().isEmpty
        ? 'Untitled node'
        : node.label.trim();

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
                width: (radius + 1) * 2,
                height: (radius + 1) * 2,
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : const Color(0xFFC8BCF6),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFFC8BCF6)
                        : Colors.transparent,
                    width: 2,
                  ),
                  boxShadow: [
                    if (isSelected)
                      BoxShadow(
                        color: const Color(0xFFC8BCF6).withValues(alpha: 0.42),
                        blurRadius: 14,
                        spreadRadius: 2,
                      ),
                  ],
                ),
                child: Icon(
                  hasEvidence
                      ? Icons.format_quote_rounded
                      : Icons.touch_app_rounded,
                  color: isSelected ? const Color(0xFF1A1918) : Colors.black87,
                  size: 15,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(
                      alpha: isSelected ? 0.15 : 0.08,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? const Color(0xFFC8BCF6)
                          : Colors.white24,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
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
                            ? const Color(0xFFC8BCF6)
                            : Colors.white38,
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
  });

  final Map<String, Offset> positions;
  final List<MapEdgeModel> edges;
  final String? selectedNodeId;

  @override
  void paint(Canvas canvas, Size size) {
    for (final edge in edges) {
      if (_isSelectedEdge(edge)) {
        continue;
      }
      _drawEdge(canvas, edge, isSelected: false);
    }

    for (final edge in edges) {
      if (_isSelectedEdge(edge)) {
        _drawEdge(canvas, edge, isSelected: true);
      }
    }
  }

  void _drawEdge(
    Canvas canvas,
    MapEdgeModel edge, {
    required bool isSelected,
  }) {
    final source = positions[edge.sourceNodeId];
    final target = positions[edge.targetNodeId];
    if (source == null || target == null) return;

    final hasSelection = selectedNodeId != null;
    final paint = Paint()
      ..color = isSelected
          ? const Color(0xFFC8BCF6).withValues(alpha: 0.86)
          : Colors.white.withValues(alpha: hasSelection ? 0.14 : 0.3)
      ..strokeWidth = isSelected ? 2.4 : 1.1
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

  @override
  bool shouldRepaint(covariant _MapEdgesPainter oldDelegate) {
    return oldDelegate.positions != positions ||
        oldDelegate.edges != edges ||
        oldDelegate.selectedNodeId != selectedNodeId;
  }
}
