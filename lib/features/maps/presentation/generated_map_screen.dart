import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/generation/presentation/generation_provenance_sheet.dart';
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
  static const double _canvasSize = 10000;
  static const double _fitNodeWidth = 188;
  static const double _fitNodeHeight = 56;
  static const double _fitPadding = 32;
  static const double _minReadableScale = 0.92;
  static const double _bottomPanelReserve = 92;

  final _mapsRepository = const MapsRepository();
  final TransformationController _transformController =
      TransformationController();

  Future<MapCanvasData>? _mapCanvasFuture;
  Map<String, Offset> _nodePositions = const {};
  int _loadedNodeCount = 0;
  int _loadedEdgeCount = 0;
  String? _canvasStatus;
  String? _selectedEvidenceNodeId;
  MapEvidenceDetails? _selectedEvidenceDetails;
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
      _selectedEvidenceNodeId = null;
      _selectedEvidenceDetails = null;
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
          if (data.positions.isNotEmpty) {
            _scheduleFitGraphToView(data.positions);
          }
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
    final isCompactWidth = viewport.width < 520;
    final rootX = isCompactWidth ? 300.0 : 380.0;
    final rootY = math.max(320.0, math.min(viewport.height * 0.44, 520.0));
    final horizontalGap = isCompactWidth ? 220.0 : 300.0;
    final verticalGap = viewport.height < 720 ? 78.0 : 92.0;

    final topology = _buildGraphTopology(nodes, edges);
    final root = topology == null
        ? null
        : _pickLayoutRoot(nodes, topology.adjacency, topology.outgoing);

    if (root != null && topology != null) {
      final rootLinks = _sortedLinkedNodes(root.id, topology, nodes);
      if (rootLinks.length >= 3) {
        return _keepPositionsInInitialView(
          _buildHubNodePositions(
            nodes: nodes,
            root: root,
            linkedNodes: rootLinks,
            rootX: rootX,
            rootY: rootY,
            horizontalGap: horizontalGap,
            verticalGap: verticalGap,
          ),
        );
      }
    }

    final layered = topology == null
        ? const <List<MapNodeModel>>[]
        : _buildLayeredNodeOrder(nodes, topology, root);
    if (layered.isNotEmpty) {
      final positions = <String, Offset>{};
      for (var layerIndex = 0; layerIndex < layered.length; layerIndex++) {
        final layer = layered[layerIndex];
        for (var index = 0; index < layer.length; index++) {
          positions[layer[index].id] = Offset(
            rootX + (layerIndex * horizontalGap),
            rootY + _centeredOffset(index, layer.length, verticalGap),
          );
        }
      }
      return _keepPositionsInInitialView(positions);
    }

    return _keepPositionsInInitialView(
      _buildFallbackNodePositions(
        nodes: nodes,
        rootX: rootX,
        rootY: rootY,
        horizontalGap: horizontalGap,
        verticalGap: verticalGap,
      ),
    );
  }

  void _scheduleFitGraphToView(Map<String, Offset> positions) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fitGraphToView(positions);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _fitGraphToView(positions);
      });
    });
  }

  void _fitGraphToView([Map<String, Offset>? positions]) {
    final effectivePositions = positions ?? _nodePositions;
    if (effectivePositions.isEmpty) {
      _transformController.value = Matrix4.identity();
      return;
    }

    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final viewWidth = math.max(1.0, screenSize.width);
    final bodyHeight = math.max(
      1.0,
      screenSize.height -
          mediaQuery.padding.top -
          kToolbarHeight -
          mediaQuery.padding.bottom,
    );
    final usableHeight = math.max(1.0, bodyHeight - _bottomPanelReserve);
    final bounds = _expandedPositionBounds(effectivePositions);
    final graphWidth = math.max(bounds.width, _fitNodeWidth);
    final graphHeight = math.max(bounds.height, _fitNodeHeight);
    final fitScale = math.min(
      1.0,
      math.min(
        (viewWidth - (_fitPadding * 2)) / graphWidth,
        (usableHeight - (_fitPadding * 2)) / graphHeight,
      ),
    );
    final scale = fitScale.clamp(_minReadableScale, 1.0).toDouble();
    final graphCenter = bounds.center;
    final targetCenter = Offset(viewWidth / 2, usableHeight / 2);

    _transformController.value = Matrix4.identity()
      ..translateByDouble(
        targetCenter.dx - (graphCenter.dx * scale),
        targetCenter.dy - (graphCenter.dy * scale),
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }

  Map<String, Offset> _keepPositionsInInitialView(
    Map<String, Offset> positions,
  ) {
    if (positions.isEmpty) return const {};

    return positions.map((id, position) {
      return MapEntry(id, _clampCanvasPosition(position));
    });
  }

  Rect _expandedPositionBounds(Map<String, Offset> positions) {
    var minX = positions.values.first.dx - (_fitNodeWidth / 2);
    var minY = positions.values.first.dy - (_fitNodeHeight / 2);
    var maxX = positions.values.first.dx + (_fitNodeWidth / 2);
    var maxY = positions.values.first.dy + (_fitNodeHeight / 2);

    for (final position in positions.values.skip(1)) {
      minX = math.min(minX, position.dx - (_fitNodeWidth / 2));
      minY = math.min(minY, position.dy - (_fitNodeHeight / 2));
      maxX = math.max(maxX, position.dx + (_fitNodeWidth / 2));
      maxY = math.max(maxY, position.dy + (_fitNodeHeight / 2));
    }

    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  Offset _clampCanvasPosition(Offset position) {
    return Offset(
      position.dx.clamp(_fitNodeWidth, _canvasSize - _fitNodeWidth).toDouble(),
      position.dy
          .clamp(_fitNodeHeight, _canvasSize - _fitNodeHeight)
          .toDouble(),
    );
  }

  Map<String, Offset> _buildFallbackNodePositions({
    required List<MapNodeModel> nodes,
    required double rootX,
    required double rootY,
    required double horizontalGap,
    required double verticalGap,
  }) {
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
        rootX + ((nx - 0.5) * horizontalGap * 1.4),
        rootY + ((ny - 0.5) * verticalGap * math.max(2, nodes.length)),
      );
    }

    return positions;
  }

  List<List<MapNodeModel>> _buildLayeredNodeOrder(
    List<MapNodeModel> nodes,
    _GraphTopology topology,
    MapNodeModel? root,
  ) {
    if (nodes.length < 2 || root == null) {
      return const [];
    }

    final visited = <String>{root.id};
    final layers = <List<MapNodeModel>>[
      [root],
    ];
    var frontier = <MapNodeModel>[root];

    while (frontier.isNotEmpty) {
      final nextIds = <String>{};
      for (final node in frontier) {
        nextIds.addAll(topology.outgoing[node.id] ?? const <String>{});
        nextIds.addAll(topology.adjacency[node.id] ?? const <String>{});
      }
      nextIds.removeWhere(visited.contains);
      if (nextIds.isEmpty) {
        break;
      }
      final nextLayer = <MapNodeModel>[];
      for (final id in nextIds) {
        final node = topology.nodesById[id];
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

  _GraphTopology? _buildGraphTopology(
    List<MapNodeModel> nodes,
    List<MapEdgeModel> edges,
  ) {
    if (nodes.length < 2 || edges.isEmpty) {
      return null;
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

    final hasConnections = adjacency.values.any((linked) => linked.isNotEmpty);
    if (!hasConnections) {
      return null;
    }

    return _GraphTopology(
      nodesById: nodesById,
      adjacency: adjacency,
      outgoing: outgoing,
    );
  }

  Map<String, Offset> _buildHubNodePositions({
    required List<MapNodeModel> nodes,
    required MapNodeModel root,
    required List<MapNodeModel> linkedNodes,
    required double rootX,
    required double rootY,
    required double horizontalGap,
    required double verticalGap,
  }) {
    final positions = <String, Offset>{root.id: Offset(rootX, rootY)};
    final visited = <String>{root.id};

    for (var index = 0; index < linkedNodes.length; index++) {
      final node = linkedNodes[index];
      final isOuterLane = index.isOdd && linkedNodes.length > 6;
      positions[node.id] = Offset(
        rootX + horizontalGap + (isOuterLane ? horizontalGap * 0.28 : 0),
        rootY + _centeredOffset(index, linkedNodes.length, verticalGap),
      );
      visited.add(node.id);
    }

    final remaining = nodes.where((node) => !visited.contains(node.id)).toList()
      ..sort((a, b) => a.label.compareTo(b.label));

    for (var index = 0; index < remaining.length; index++) {
      positions[remaining[index].id] = Offset(
        rootX + (horizontalGap * 1.45),
        rootY + _centeredOffset(index, remaining.length, verticalGap),
      );
    }

    return positions;
  }

  List<MapNodeModel> _sortedLinkedNodes(
    String nodeId,
    _GraphTopology topology,
    List<MapNodeModel> nodes,
  ) {
    final linkedIds = <String>{
      ...?topology.outgoing[nodeId],
      ...?topology.adjacency[nodeId],
    };
    final linkedNodes = <MapNodeModel>[];
    for (final node in nodes) {
      if (linkedIds.contains(node.id)) {
        linkedNodes.add(node);
      }
    }
    linkedNodes.sort((a, b) => a.label.compareTo(b.label));
    return linkedNodes;
  }

  double _centeredOffset(int index, int count, double gap) {
    if (count <= 1) return 0;
    return (index - ((count - 1) / 2)) * gap;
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

    final sorted = [...nodes]
      ..sort((a, b) {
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
      _mapsRepository.updateNodePosition(
        nodeId: nodeId,
        x: next.dx,
        y: next.dy,
      );
    });
  }

  void _showNodeEvidencePreview(MapNodeModel node, MapCanvasData data) {
    final details = buildMapEvidenceDetails(selectedNode: node, data: data);
    setState(() {
      _selectedEvidenceNodeId = node.id;
      _selectedEvidenceDetails = details;
    });
  }

  void _openSelectedEvidenceSheet() {
    final details = _selectedEvidenceDetails;
    if (details == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _NodeEvidenceSheet(details: details),
    );
  }

  void _dismissEvidencePreview() {
    setState(() {
      _selectedEvidenceNodeId = null;
      _selectedEvidenceDetails = null;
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

  void _showGenerationDetails() {
    showGenerationProvenanceSheet(
      context: context,
      provenance: widget.map.provenance,
      outputLabel: 'map',
      createdAt: widget.map.createdAt,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final title = widget.map.title.trim().isEmpty
        ? 'Generated Node Map'
        : widget.map.title.trim();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemOverlayStyleFor(tokens, Theme.of(context).brightness),
      child: Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        elevation: 0,
        iconTheme: IconThemeData(color: tokens.textPrimary),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _relativeTime(widget.map.updatedAt),
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Generation details',
            onPressed: _showGenerationDetails,
            icon: const Icon(Icons.info_outline_rounded),
          ),
          IconButton(
            tooltip: 'Reset view',
            onPressed: () {
              _fitGraphToView();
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
            constrained: false,
            boundaryMargin: const EdgeInsets.all(5000),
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
                onNodeSelected: _showNodeEvidencePreview,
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
                    tokens.canvas.withValues(alpha: 0.16),
                    Colors.transparent,
                    tokens.canvas.withValues(alpha: 0.16),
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
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_selectedEvidenceDetails != null) ...[
                      _EvidencePreviewCard(
                        details: _selectedEvidenceDetails!,
                        onDismiss: _dismissEvidencePreview,
                        onReviewEvidence: _openSelectedEvidenceSheet,
                      ),
                      const SizedBox(height: 10),
                    ],
                    IgnorePointer(
                      child: _MapStatusDock(
                        nodeCount: _loadedNodeCount,
                        edgeCount: _loadedEdgeCount,
                        zoomPercent: (_currentScale * 100).round(),
                        evidenceState: _selectedEvidenceNodeId == null
                            ? 'Tap node'
                            : 'Selected',
                        status: _canvasStatus,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _EvidencePreviewCard extends StatelessWidget {
  const _EvidencePreviewCard({
    required this.details,
    required this.onDismiss,
    required this.onReviewEvidence,
  });

  final MapEvidenceDetails details;
  final VoidCallback onDismiss;
  final VoidCallback onReviewEvidence;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final node = details.selectedNode;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.surfaceStrong,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: tokens.studio.withValues(
              alpha: 0.2,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: Theme.of(context).brightness == Brightness.dark
                    ? 0.3
                    : 0.12,
              ),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _EvidenceBadge(label: 'Selected concept'),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close preview',
                    onPressed: onDismiss,
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 44,
                    ),
                    style: IconButton.styleFrom(
                      foregroundColor: tokens.textSecondary,
                    ),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                _displayNodeLabel(node),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  height: 1.18,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _previewTextForNode(node),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _PreviewMetaPill(
                    icon: Icons.fact_check_outlined,
                    label: _hasNodeEvidence(node)
                        ? 'Node evidence'
                        : 'No node evidence',
                  ),
                  const SizedBox(width: 8),
                  _PreviewMetaPill(
                    icon: Icons.account_tree_outlined,
                    label: _connectionCountLabel(details.connections.length),
                  ),
                  const Spacer(),
                  _ReviewEvidenceButton(onTap: onReviewEvidence),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GraphTopology {
  const _GraphTopology({
    required this.nodesById,
    required this.adjacency,
    required this.outgoing,
  });

  final Map<String, MapNodeModel> nodesById;
  final Map<String, Set<String>> adjacency;
  final Map<String, Set<String>> outgoing;
}

String _displayNodeLabel(MapNodeModel node) {
  final label = node.label.trim();
  return label.isEmpty ? 'Untitled node' : label;
}

String _connectionCountLabel(int count) {
  return '$count connection${count == 1 ? '' : 's'}';
}

bool _hasNodeEvidence(MapNodeModel node) {
  final evidence = node.evidence?.trim();
  return evidence != null && evidence.isNotEmpty;
}

String _previewTextForNode(MapNodeModel node) {
  final evidence = node.evidence?.trim();
  if (evidence != null && evidence.isNotEmpty) {
    return evidence;
  }

  final body = node.body?.trim();
  if (body != null && body.isNotEmpty) {
    return body;
  }

  return 'Review this concept and its saved map connections.';
}

class _EvidenceBadge extends StatelessWidget {
  const _EvidenceBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.studioSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: tokens.studio.withValues(
            alpha: 0.24,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 13,
              color: tokens.studio,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: tokens.studio,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewMetaPill extends StatelessWidget {
  const _PreviewMetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: tokens.studio),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewEvidenceButton extends StatelessWidget {
  const _ReviewEvidenceButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Semantics(
      button: true,
      label: 'Review full evidence',
      child: Material(
        color: tokens.studio,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Evidence',
                  style: TextStyle(
                    color: tokens.textInverse,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: 16,
                  color: tokens.textInverse,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NodeEvidenceSheet extends StatelessWidget {
  const _NodeEvidenceSheet({required this.details});

  final MapEvidenceDetails details;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final node = details.selectedNode;
    final summary = node.body?.trim();

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surfaceStrong,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Center(
                        child: Container(
                          width: 44,
                          height: 4,
                          decoration: BoxDecoration(
                            color: tokens.borderStrong,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close evidence review',
                      onPressed: () => Navigator.of(context).pop(),
                      constraints: const BoxConstraints.tightFor(
                        width: 44,
                        height: 44,
                      ),
                      style: IconButton.styleFrom(
                        foregroundColor: tokens.textSecondary,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    const _EvidenceBadge(label: 'Evidence inspector'),
                    _SheetMetricPill(
                      icon: Icons.account_tree_outlined,
                      label: _connectionCountLabel(details.connections.length),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  _displayNodeLabel(node),
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    height: 1.18,
                  ),
                ),
                const SizedBox(height: 18),
                const _EvidenceSectionTitle(
                  label: 'Evidence snippet',
                  icon: Icons.fact_check_outlined,
                ),
                const SizedBox(height: 10),
                _EvidenceBlock(
                  evidence: node.evidence,
                  fallback: 'No evidence snippet was saved for this node yet.',
                ),
                if (summary != null && summary.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _NodeSummaryBlock(summary: summary),
                ],
                const SizedBox(height: 24),
                const _EvidenceSectionTitle(
                  label: 'Connection context',
                  icon: Icons.account_tree_outlined,
                ),
                const SizedBox(height: 10),
                if (details.connections.isEmpty)
                  const _EmptyEvidenceState(
                    message: 'No saved connections for this node.',
                  )
                else
                  ...details.connectionGroups.map(
                    (group) => group.isCollection
                        ? _ExampleEvidenceCollection(group)
                        : _ConnectionEvidenceItem(group.connections.single),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetMetricPill extends StatelessWidget {
  const _SheetMetricPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: tokens.textSecondary),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EvidenceSectionTitle extends StatelessWidget {
  const _EvidenceSectionTitle({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Row(
      children: [
        Icon(icon, size: 16, color: tokens.studio),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
      ],
    );
  }
}

class _EmptyEvidenceState extends StatelessWidget {
  const _EmptyEvidenceState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              Icons.info_outline_rounded,
              color: tokens.textSecondary,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NodeSummaryBlock extends StatelessWidget {
  const _NodeSummaryBlock({required this.summary});

  final String summary;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Concept summary',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 11,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              summary,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConnectionEvidenceItem extends StatelessWidget {
  const _ConnectionEvidenceItem(this.connection);

  final MapEvidenceConnection connection;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final connectedLabel = _displayNodeLabel(connection.connectedNode);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 72,
            decoration: BoxDecoration(
              color: tokens.studio.withValues(alpha: 0.38),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${connection.directionLabel} $connectedLabel',
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 12,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  connection.displayLabel,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 15,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 9),
                _EvidenceBlock(
                  evidence: connection.edge.evidence,
                  fallback: 'No edge evidence was saved for this connection.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExampleEvidenceCollection extends StatelessWidget {
  const _ExampleEvidenceCollection(this.group);

  final MapEvidenceConnectionGroup group;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final count = group.connections.length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        container: true,
        label: 'Examples, $count connections',
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surfaceTint,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.library_books_outlined,
                      size: 17,
                      color: tokens.studio,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        group.label,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 15,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    _SheetMetricPill(
                      icon: Icons.account_tree_outlined,
                      label: '$count',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(height: 1, color: tokens.border),
                const SizedBox(height: 2),
                for (var index = 0; index < group.connections.length; index++)
                  _ExampleEvidenceRow(
                    connection: group.connections[index],
                    showDivider: index < group.connections.length - 1,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExampleEvidenceRow extends StatelessWidget {
  const _ExampleEvidenceRow({
    required this.connection,
    required this.showDivider,
  });

  final MapEvidenceConnection connection;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final evidence = connection.edge.evidence?.trim();
    final connectedLabel = _displayNodeLabel(connection.connectedNode);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${connection.directionLabel} $connectedLabel',
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            evidence == null || evidence.isEmpty
                ? 'No edge evidence was saved for this connection.'
                : evidence,
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 13,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (showDivider) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: tokens.border),
          ],
        ],
      ),
    );
  }
}

class _EvidenceBlock extends StatelessWidget {
  const _EvidenceBlock({required this.evidence, required this.fallback});

  final String? evidence;
  final String fallback;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final value = evidence?.trim();
    final hasEvidence = value != null && value.isNotEmpty;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: hasEvidence
            ? tokens.studioSoft
            : tokens.surfaceTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasEvidence
              ? tokens.studio.withValues(alpha: 0.28)
              : tokens.border,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              hasEvidence
                  ? Icons.format_quote_rounded
                  : Icons.info_outline_rounded,
              color: hasEvidence
                  ? tokens.studio
                  : tokens.textSecondary,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                hasEvidence ? value : fallback,
                style: TextStyle(
                  color: hasEvidence
                      ? tokens.textPrimary
                      : tokens.textSecondary,
                  fontSize: 14,
                  height: 1.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapStatusDock extends StatelessWidget {
  const _MapStatusDock({
    required this.nodeCount,
    required this.edgeCount,
    required this.zoomPercent,
    required this.evidenceState,
    required this.status,
  });

  final int nodeCount;
  final int edgeCount;
  final int zoomPercent;
  final String evidenceState;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final summary = status ?? 'Map metrics are loading.';

    return Semantics(
      label: summary,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surfaceStrong,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: tokens.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark
                      ? 0.28
                      : 0.1,
                ),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Wrap(
              alignment: WrapAlignment.center,
              runAlignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                _StatusPill(
                  icon: Icons.hub_rounded,
                  label: 'Nodes',
                  value: '$nodeCount',
                ),
                _StatusPill(
                  icon: Icons.timeline_rounded,
                  label: 'Edges',
                  value: '$edgeCount',
                ),
                _StatusPill(
                  icon: Icons.center_focus_strong_rounded,
                  label: 'Zoom',
                  value: '$zoomPercent%',
                  compact: true,
                ),
                _StatusPill(
                  icon: Icons.info_outline_rounded,
                  label: 'Evidence',
                  value: evidenceState,
                  emphasized: evidenceState != 'Tap node',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.label,
    required this.value,
    this.compact = false,
    this.emphasized = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool compact;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final foreground = emphasized
        ? tokens.studio
        : tokens.textSecondary;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: emphasized
            ? tokens.studioSoft
            : tokens.surfaceTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: emphasized
              ? tokens.studio.withValues(alpha: 0.32)
              : tokens.border,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(10, 7, compact ? 10 : 12, 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              value,
              style: TextStyle(
                color: emphasized
                    ? tokens.textPrimary
                    : tokens.studio,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
