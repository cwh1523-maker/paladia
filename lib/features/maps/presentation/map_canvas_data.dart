import 'dart:ui';

import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';

class MapCanvasData {
  const MapCanvasData({
    required this.nodes,
    required this.edges,
    required this.positions,
  });

  final List<MapNodeModel> nodes;
  final List<MapEdgeModel> edges;
  final Map<String, Offset> positions;
}
