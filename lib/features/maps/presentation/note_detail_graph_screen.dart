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
                painter: _MapEdgesPainter(positions: nodePositions, edges: data.edges),
              ),
            ),
            ...data.nodes.map((node) {
              final pos = nodePositions[node.id] ?? Offset(canvasSize / 2, canvasSize / 2);
              return Positioned(
                left: pos.dx - 20,
                top: pos.dy - 20,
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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onPanUpdate: (d) => onPanUpdate(d.delta),
      child: SizedBox(
        width: 240,
        height: 64,
        child: Row(
          children: [
            Container(
              width: (radius + 4) * 2,
              height: (radius + 4) * 2,
              decoration: BoxDecoration(
                color: isSelected ? Colors.white : const Color(0xFFC8BCF6),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? const Color(0xFFC8BCF6) : Colors.transparent,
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
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: isSelected ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected ? const Color(0xFFC8BCF6) : Colors.white24,
                  ),
                ),
                child: Text(
                  node.label,
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapEdgesPainter extends CustomPainter {
  const _MapEdgesPainter({required this.positions, required this.edges});

  final Map<String, Offset> positions;
  final List<MapEdgeModel> edges;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white30
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    for (final edge in edges) {
      final source = positions[edge.sourceNodeId];
      final target = positions[edge.targetNodeId];
      if (source == null || target == null) continue;
      canvas.drawLine(source, target, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MapEdgesPainter oldDelegate) {
    return oldDelegate.positions != positions || oldDelegate.edges != edges;
  }
}
