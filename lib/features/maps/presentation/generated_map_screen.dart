import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/map_canvas_data.dart';
import 'package:nexus/features/maps/presentation/note_detail_graph_screen.dart';

class GeneratedMapScreen extends StatefulWidget {
  const GeneratedMapScreen({super.key, required this.map});

  final MapModel map;

  @override
  State<GeneratedMapScreen> createState() => _GeneratedMapScreenState();
}

class _GeneratedMapScreenState extends State<GeneratedMapScreen> {
  static const double _canvasSize = 4000;
  static const Color _darkCanvas = Color(0xFF1A1918);
  static const Color _primaryPurple = Color(0xFFC8BCF6);
  static const Color _textGrey = Color(0xFFC0BFBD);

  final _mapsRepository = const MapsRepository();
  final TransformationController _transformController =
      TransformationController();

  Future<MapCanvasData>? _mapCanvasFuture;
  Map<String, Offset> _nodePositions = const {};
  int _loadedNodeCount = 0;
  int _loadedEdgeCount = 0;
  String? _canvasStatus;
  double _currentScale = 1.0;
  Timer? _persistDebounce;

  @override
  void initState() {
    super.initState();
    _transformController.value = Matrix4.identity();
    _transformController.addListener(_onTransformChanged);
    _loadMap();
  }

  @override
  void dispose() {
    _persistDebounce?.cancel();
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final nextScale = _transformController.value.getMaxScaleOnAxis();
    if ((nextScale - _currentScale).abs() < 0.02 || !mounted) {
      return;
    }
    setState(() {
      _currentScale = nextScale;
    });
  }

  void _loadMap() {
    final future = _fetchMapCanvasData(widget.map.id);
    setState(() {
      _mapCanvasFuture = future;
      _loadedNodeCount = 0;
      _loadedEdgeCount = 0;
      _canvasStatus = null;
    });

    future
        .then((data) {
          if (!mounted) return;
          setState(() {
            _nodePositions = data.positions;
            _loadedNodeCount = data.nodes.length;
            _loadedEdgeCount = data.edges.length;
            _canvasStatus = data.nodes.isEmpty
                ? 'No generated nodes yet.'
                : 'Loaded ${data.nodes.length} nodes and ${data.edges.length} edges.';
          });
        })
        .catchError((_) {
          if (!mounted) return;
          setState(() {
            _canvasStatus = 'Failed to load this map.';
          });
        });
  }

  Future<MapCanvasData> _fetchMapCanvasData(String mapId) async {
    final results = await Future.wait<dynamic>([
      _mapsRepository.fetchMapNodes(mapId),
      _mapsRepository.fetchMapEdges(mapId),
    ]);

    final nodes = results[0] as List<MapNodeModel>;
    final edges = results[1] as List<MapEdgeModel>;
    final positions = _normalizeNodePositions(nodes);

    return MapCanvasData(nodes: nodes, edges: edges, positions: positions);
  }

  Map<String, Offset> _normalizeNodePositions(List<MapNodeModel> nodes) {
    if (nodes.isEmpty) return const {};

    final viewport = MediaQuery.sizeOf(context);
    final safeLeft = 96.0;
    final safeRight = math.max(safeLeft + 1, viewport.width - 96.0);
    final safeTop = 140.0;
    final safeBottom = math.max(safeTop + 1, viewport.height - 190.0);

    var minX = nodes.first.x;
    var minY = nodes.first.y;
    var maxX = nodes.first.x;
    var maxY = nodes.first.y;

    for (final node in nodes) {
      minX = math.min(minX, node.x);
      minY = math.min(minY, node.y);
      maxX = math.max(maxX, node.x);
      maxY = math.max(maxY, node.y);
    }

    final width = maxX - minX;
    final height = maxY - minY;
    final positions = <String, Offset>{};

    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final nx = width < 1
          ? (nodes.length == 1 ? 0.5 : i / (nodes.length - 1))
          : ((node.x - minX) / width).clamp(0.0, 1.0).toDouble();
      final ny = height < 1
          ? (nodes.length == 1 ? 0.5 : (0.2 + (0.6 * (i / (nodes.length - 1)))))
          : ((node.y - minY) / height).clamp(0.0, 1.0).toDouble();

      positions[node.id] = Offset(
        safeLeft + ((safeRight - safeLeft) * nx),
        safeTop + ((safeBottom - safeTop) * ny),
      );
    }

    return positions;
  }

  void _handleNodeDrag(String nodeId, Offset delta) {
    final current = _nodePositions[nodeId];
    if (current == null) return;

    final next = Offset(
      (current.dx + delta.dx).clamp(40.0, _canvasSize - 40.0),
      (current.dy + delta.dy).clamp(40.0, _canvasSize - 40.0),
    );

    setState(() {
      _nodePositions = {..._nodePositions, nodeId: next};
    });

    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 220), () {
      _mapsRepository.updateNodePosition(nodeId: nodeId, x: next.dx, y: next.dy);
    });
  }

  String _relativeTime(DateTime input) {
    final now = DateTime.now();
    final difference = now.difference(input.toLocal());

    if (difference.inMinutes < 1) return 'Updated just now';
    if (difference.inHours < 1) return 'Updated ${difference.inMinutes}m ago';
    if (difference.inDays < 1) return 'Updated ${difference.inHours}h ago';
    if (difference.inDays < 7) return 'Updated ${difference.inDays}d ago';
    return 'Updated ${input.day}/${input.month}/${input.year}';
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.map.title.trim().isEmpty ? 'Generated Node Map' : widget.map.title.trim();

    return Scaffold(
      backgroundColor: _darkCanvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _relativeTime(widget.map.updatedAt),
              style: const TextStyle(
                color: _textGrey,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Reset view',
            onPressed: () {
              _transformController.value = Matrix4.identity();
            },
            icon: const Icon(Icons.center_focus_strong_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          InteractiveViewer(
            transformationController: _transformController,
            boundaryMargin: const EdgeInsets.all(2000),
            minScale: 0.1,
            maxScale: 4.0,
            child: Container(
              width: _canvasSize,
              height: _canvasSize,
              decoration: const BoxDecoration(
                image: DecorationImage(
                  image: AssetImage('assets/grid_pattern.png'),
                  repeat: ImageRepeat.repeat,
                  opacity: 0.05,
                ),
              ),
              child: NoteDetailGraphScreen(
                selectedMapId: widget.map.id,
                mapCanvasFuture: _mapCanvasFuture,
                nodePositions: _nodePositions,
                canvasSize: _canvasSize,
                onNodeDrag: _handleNodeDrag,
              ),
            ),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.16),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.16),
                  ],
                  stops: const [0, 0.18, 1],
                ),
              ),
              child: const SizedBox.expand(),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.34),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.24),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _MetricChip(label: 'Nodes', value: '$_loadedNodeCount'),
                            _MetricChip(label: 'Edges', value: '$_loadedEdgeCount'),
                            _MetricChip(
                              label: 'Zoom',
                              value: '${(_currentScale * 100).round()}%',
                            ),
                          ],
                        ),
                      ),
                      if (_canvasStatus != null) ...[
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            _canvasStatus!,
                            textAlign: TextAlign.right,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _textGrey,
                              fontSize: 12,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white10),
      ),
      child: RichText(
        text: TextSpan(
          children: [
            const TextSpan(
              style: TextStyle(
                color: _GeneratedMapScreenState._textGrey,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: const TextStyle(
                color: _GeneratedMapScreenState._primaryPurple,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
