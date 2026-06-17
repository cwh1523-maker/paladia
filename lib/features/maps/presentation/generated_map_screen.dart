import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/map_canvas_data.dart';
import 'package:nexus/features/maps/presentation/map_evidence_details.dart';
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
  String? _selectedEvidenceNodeId;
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
    final positions = _normalizeNodePositions(nodes, edges);

    return MapCanvasData(nodes: nodes, edges: edges, positions: positions);
  }

  Map<String, Offset> _normalizeNodePositions(
    List<MapNodeModel> nodes,
    List<MapEdgeModel> edges,
  ) {
    if (nodes.isEmpty) return const {};

    final viewport = MediaQuery.sizeOf(context);
    final availableWidth = math.max(1.0, viewport.width - 32);
    const nodeWidth = 188.0;
    final minCenterX = 16.0 + (nodeWidth / 2);
    final maxCenterX = math.max(
      minCenterX + 1,
      viewport.width - 16.0 - (nodeWidth / 2),
    );
    final top = 132.0;
    final rowHeight = 86.0;
    final columns = availableWidth >= 560
        ? 3
        : availableWidth >= (nodeWidth * 2.2)
            ? 2
            : 1;

    final layered = _buildLayeredNodeOrder(nodes, edges);
    if (layered.isNotEmpty) {
      final positions = <String, Offset>{};
      var rowCursor = 0;
      for (var layerIndex = 0; layerIndex < layered.length; layerIndex++) {
        final layer = layered[layerIndex];
        final layerRows = (layer.length / columns).ceil();
        for (var index = 0; index < layer.length; index++) {
          final row = rowCursor + (index ~/ columns);
          final indexInRow = index % columns;
          final itemsInRow = math.min(
            columns,
            layer.length - ((index ~/ columns) * columns),
          );
          final x = itemsInRow == 1
              ? viewport.width / 2
              : minCenterX +
                  ((maxCenterX - minCenterX) *
                      (indexInRow / (itemsInRow - 1)));
          positions[layer[index].id] = Offset(x, top + (row * rowHeight));
        }
        rowCursor += math.max(1, layerRows);
      }
      return positions;
    }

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
    final safeBottom = math.max(top + rowHeight, viewport.height - 210.0);

    for (var i = 0; i < nodes.length; i++) {
      final node = nodes[i];
      final nx = width < 1
          ? (nodes.length == 1 ? 0.5 : i / (nodes.length - 1))
          : ((node.x - minX) / width).clamp(0.0, 1.0).toDouble();
      final ny = height < 1
          ? (nodes.length == 1 ? 0.5 : (0.2 + (0.6 * (i / (nodes.length - 1)))))
          : ((node.y - minY) / height).clamp(0.0, 1.0).toDouble();

      positions[node.id] = Offset(
        minCenterX + ((maxCenterX - minCenterX) * nx),
        top + ((safeBottom - top) * ny),
      );
    }

    return positions;
  }

  List<List<MapNodeModel>> _buildLayeredNodeOrder(
    List<MapNodeModel> nodes,
    List<MapEdgeModel> edges,
  ) {
    if (nodes.length < 2 || edges.isEmpty) {
      return const [];
    }

    final nodesById = {for (final node in nodes) node.id: node};
    final adjacency = <String, Set<String>>{
      for (final node in nodes) node.id: <String>{},
    };
    final outgoing = <String, Set<String>>{
      for (final node in nodes) node.id: <String>{},
    };

    for (final edge in edges) {
      if (!nodesById.containsKey(edge.sourceNodeId) ||
          !nodesById.containsKey(edge.targetNodeId) ||
          edge.sourceNodeId == edge.targetNodeId) {
        continue;
      }
      adjacency[edge.sourceNodeId]?.add(edge.targetNodeId);
      adjacency[edge.targetNodeId]?.add(edge.sourceNodeId);
      outgoing[edge.sourceNodeId]?.add(edge.targetNodeId);
    }

    final root = _pickLayoutRoot(nodes, adjacency, outgoing);
    final visited = <String>{root.id};
    final layers = <List<MapNodeModel>>[
      [root],
    ];
    var frontier = <MapNodeModel>[root];

    while (frontier.isNotEmpty) {
      final nextIds = <String>{};
      for (final node in frontier) {
        nextIds.addAll(outgoing[node.id] ?? const <String>{});
        nextIds.addAll(adjacency[node.id] ?? const <String>{});
      }
      nextIds.removeWhere(visited.contains);
      if (nextIds.isEmpty) {
        break;
      }
      final nextLayer = <MapNodeModel>[];
      for (final id in nextIds) {
        final node = nodesById[id];
        if (node != null) {
          nextLayer.add(node);
        }
      }
      nextLayer.sort((a, b) => a.label.compareTo(b.label));
      visited.addAll(nextLayer.map((node) => node.id));
      layers.add(nextLayer);
      frontier = nextLayer;
    }

    final remaining = nodes.where((node) => !visited.contains(node.id)).toList()
      ..sort((a, b) => a.label.compareTo(b.label));
    if (remaining.isNotEmpty) {
      layers.add(remaining);
    }

    return layers;
  }

  MapNodeModel _pickLayoutRoot(
    List<MapNodeModel> nodes,
    Map<String, Set<String>> adjacency,
    Map<String, Set<String>> outgoing,
  ) {
    final coreNodes = nodes.where(
      (node) => node.nodeType.toLowerCase() == 'core',
    );
    if (coreNodes.isNotEmpty) {
      return coreNodes.first;
    }

    final sorted = [...nodes]..sort((a, b) {
        final bScore =
            (adjacency[b.id]?.length ?? 0) + (outgoing[b.id]?.length ?? 0);
        final aScore =
            (adjacency[a.id]?.length ?? 0) + (outgoing[a.id]?.length ?? 0);
        final scoreCompare = bScore.compareTo(aScore);
        if (scoreCompare != 0) return scoreCompare;
        return a.label.compareTo(b.label);
      });
    return sorted.first;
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

  void _showNodeEvidenceSheet(MapNodeModel node, MapCanvasData data) {
    final details = buildMapEvidenceDetails(selectedNode: node, data: data);
    setState(() {
      _selectedEvidenceNodeId = node.id;
    });

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _NodeEvidenceSheet(details: details),
    ).whenComplete(() {
      if (!mounted || _selectedEvidenceNodeId != node.id) {
        return;
      }
      setState(() {
        _selectedEvidenceNodeId = null;
      });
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
                selectedNodeId: _selectedEvidenceNodeId,
                onNodeDrag: _handleNodeDrag,
                onNodeSelected: _showNodeEvidenceSheet,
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
                            _MetricChip(
                              label: 'Evidence',
                              value: _selectedEvidenceNodeId == null
                                  ? 'Tap node'
                                  : 'Open',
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

class _NodeEvidenceSheet extends StatelessWidget {
  const _NodeEvidenceSheet({required this.details});

  final MapEvidenceDetails details;

  static const Color _sheetSurface = Color(0xFF242220);
  static const Color _textMuted = Color(0xFFC0BFBD);
  static const Color _accent = Color(0xFFC8BCF6);

  @override
  Widget build(BuildContext context) {
    final node = details.selectedNode;
    final body = node.body?.trim();

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: _sheetSurface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _accent.withValues(alpha: 0.28),
                        ),
                      ),
                      child: const Icon(
                        Icons.info_outline_rounded,
                        color: _accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Evidence review',
                            style: TextStyle(
                              color: _textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          _connectionCountText(details.connections.length),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  node.label.trim().isEmpty
                      ? 'Untitled node'
                      : node.label.trim(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  body == null || body.isEmpty
                      ? 'No node description saved.'
                      : body,
                  style: const TextStyle(
                    color: _textMuted,
                    fontSize: 14,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 18),
                _EvidenceBlock(
                  title: 'Node evidence',
                  evidence: node.evidence,
                  fallback: 'No node evidence saved for this node.',
                ),
                const SizedBox(height: 22),
                const Text(
                  'Related connections',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                if (details.connections.isEmpty)
                  const Text(
                    'No related connections saved for this node.',
                    style: TextStyle(
                      color: _textMuted,
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                    ),
                  )
                else
                  ...details.connections.map(_ConnectionEvidenceItem.new),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _connectionCountText(int count) {
    return Text(
      '$count related connection${count == 1 ? '' : 's'}',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _ConnectionEvidenceItem extends StatelessWidget {
  const _ConnectionEvidenceItem(this.connection);

  final MapEvidenceConnection connection;

  @override
  Widget build(BuildContext context) {
    final connectedLabel = connection.connectedNode.label.trim().isEmpty
        ? 'Untitled node'
        : connection.connectedNode.label.trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white10),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${connection.directionLabel} $connectedLabel',
                style: const TextStyle(
                  color: _NodeEvidenceSheet._textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                connection.displayLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              _EvidenceBlock(
                title: 'Edge evidence',
                evidence: connection.edge.evidence,
                fallback: 'No edge evidence saved for this connection.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EvidenceBlock extends StatelessWidget {
  const _EvidenceBlock({
    required this.title,
    required this.evidence,
    required this.fallback,
  });

  final String title;
  final String? evidence;
  final String fallback;

  @override
  Widget build(BuildContext context) {
    final value = evidence?.trim();
    final hasEvidence = value != null && value.isNotEmpty;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: hasEvidence
            ? _NodeEvidenceSheet._accent.withValues(alpha: 0.1)
            : Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasEvidence
              ? _NodeEvidenceSheet._accent.withValues(alpha: 0.32)
              : Colors.white10,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: hasEvidence
                    ? _NodeEvidenceSheet._accent
                    : _NodeEvidenceSheet._textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasEvidence ? value : fallback,
              style: TextStyle(
                color: hasEvidence ? Colors.white : _NodeEvidenceSheet._textMuted,
                fontSize: 14,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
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
