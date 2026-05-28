import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/presentation/note_editor_screen.dart';
import 'package:nexus/features/notes/presentation/notes_directory_screen.dart';
import 'package:nexus/features/profile/presentation/profile_screen.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MainMapScreen extends StatefulWidget {
  const MainMapScreen({super.key});

  @override
  State<MainMapScreen> createState() => _MainMapScreenState();
}

class _MainMapScreenState extends State<MainMapScreen>
    with WidgetsBindingObserver {
  static const double _canvasSize = 4000;
  static const double _nodeRadius = 14;

  final _mapsRepository = const MapsRepository();
  final TransformationController _transformController = TransformationController();

  bool _isDashboardOpen = false;
  String? _selectedMapId;
  String? _selectedMapTitle;
  Future<_MapCanvasData>? _mapCanvasFuture;
  Map<String, Offset> _nodePositions = const {};
  int _loadedNodeCount = 0;
  int _loadedEdgeCount = 0;
  String? _canvasStatus;
  double _currentScale = 1.0;
  Timer? _persistDebounce;

  late Future<List<MapModel>> _mapsFuture;
  late Stream<List<NoteModel>> _notesStream;
  Map<String, Offset> _mainGraphPositions = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mapsFuture = _mapsRepository.fetchMaps();
    _notesStream = _buildNotesStream();
    _transformController.value = Matrix4.identity();
    _transformController.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _persistDebounce?.cancel();
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reloadMaps();
    }
  }

  void _reloadMaps() {
    setState(() {
      _mapsFuture = _mapsRepository.fetchMaps();
      _notesStream = _buildNotesStream();
    });
  }

  Stream<List<NoteModel>> _buildNotesStream() {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return Stream<List<NoteModel>>.value(const <NoteModel>[]);
    }

    return Supabase.instance.client
        .from('notes')
        .stream(primaryKey: ['id'])
        .map(
          (rows) {
            final filtered = rows
                .cast<Map<String, dynamic>>()
                .where(
                  (row) =>
                      row['owner_id'] == user.id &&
                      row['archived_at'] == null,
                )
                .map(NoteModel.fromMap)
                .toList();
            filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
            return filtered;
          },
        );
  }

  void _onTransformChanged() {
    final nextScale = _transformController.value.getMaxScaleOnAxis();
    if ((nextScale - _currentScale).abs() < 0.02) return;
    if (!mounted) return;
    setState(() {
      _currentScale = nextScale;
    });
  }

  Map<String, Offset> _buildMainGraphPositions(List<NoteModel> notes) {
    if (notes.isEmpty) return const {};

    final viewport = MediaQuery.sizeOf(context);
    final center = Offset(viewport.width / 2, viewport.height / 2 + 60);
    final maxRadius = math.min(viewport.width, viewport.height) * 0.28;

    final sorted = [...notes]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final positions = <String, Offset>{};

    for (var i = 0; i < sorted.length; i++) {
      final note = sorted[i];
      final t = i / math.max(1, sorted.length - 1);
      final angle = (i * 2.3999632297);
      final radius = 36 + (maxRadius * math.sqrt(t));
      positions[note.id] = Offset(
        center.dx + (radius * math.cos(angle)),
        center.dy + (radius * math.sin(angle)),
      );
    }

    return positions;
  }

  Map<String, Offset> _syncMainGraphPositions(List<NoteModel> notes) {
    final seeded = _buildMainGraphPositions(notes);
    if (_mainGraphPositions.isEmpty) {
      _mainGraphPositions = seeded;
      return _mainGraphPositions;
    }

    final next = <String, Offset>{};
    for (final note in notes) {
      next[note.id] = _mainGraphPositions[note.id] ?? seeded[note.id]!;
    }
    _mainGraphPositions = next;
    return _mainGraphPositions;
  }

  void _dragMainNode(String noteId, Offset delta) {
    final current = _mainGraphPositions[noteId];
    if (current == null) return;

    final viewport = MediaQuery.sizeOf(context);
    final next = Offset(
      (current.dx + delta.dx).clamp(30.0, viewport.width - 30.0),
      (current.dy + delta.dy).clamp(180.0, viewport.height - 170.0),
    );

    setState(() {
      _mainGraphPositions = {
        ..._mainGraphPositions,
        noteId: next,
      };
    });
  }

  Future<_MapCanvasData> _fetchMapCanvasData(String mapId) async {
    final results = await Future.wait<dynamic>([
      _mapsRepository.fetchMapNodes(mapId),
      _mapsRepository.fetchMapEdges(mapId),
    ]);

    final nodes = results[0] as List<MapNodeModel>;
    final edges = results[1] as List<MapEdgeModel>;
    final positions = _normalizeNodePositions(nodes);

    return _MapCanvasData(nodes: nodes, edges: edges, positions: positions);
  }

  Map<String, Offset> _normalizeNodePositions(List<MapNodeModel> nodes) {
    if (nodes.isEmpty) return const {};

    final viewport = MediaQuery.sizeOf(context);
    final safeLeft = 110.0;
    final safeRight = math.max(safeLeft + 1, viewport.width - 110.0);
    final safeTop = 240.0;
    final safeBottom = math.max(safeTop + 1, viewport.height - 260.0);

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

  void _openMap(MapModel map) {
    final future = _fetchMapCanvasData(map.id);
    setState(() {
      _selectedMapId = map.id;
      _selectedMapTitle = map.title;
      _mapCanvasFuture = future;
      _isDashboardOpen = false;
      _loadedNodeCount = 0;
      _loadedEdgeCount = 0;
      _canvasStatus = null;
    });

    future.then((data) {
      if (!mounted) return;
      setState(() {
        _nodePositions = data.positions;
        _loadedNodeCount = data.nodes.length;
        _loadedEdgeCount = data.edges.length;
        _canvasStatus = data.nodes.isEmpty
            ? 'Selected map has no generated nodes.'
            : 'Loaded ${data.nodes.length} nodes and ${data.edges.length} edges.';
      });
      _focusCanvasOnPositions(data.positions.values);
      if (data.nodes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This map has no generated nodes yet.'),
          ),
        );
      }
    }).catchError((_) {
      if (!mounted) return;
      setState(() {
        _canvasStatus = 'Failed to load selected map.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to open selected map.'),
        ),
      );
    });
  }

  void _focusCanvasOnPositions(Iterable<Offset> _) {
    _transformController.value = Matrix4.identity();
  }

  void _handleNodeDrag(String nodeId, Offset delta) {
    final current = _nodePositions[nodeId];
    if (current == null) return;

    final next = Offset(
      (current.dx + delta.dx).clamp(40.0, _canvasSize - 40.0),
      (current.dy + delta.dy).clamp(40.0, _canvasSize - 40.0),
    );

    setState(() {
      _nodePositions = {
        ..._nodePositions,
        nodeId: next,
      };
    });

    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 220), () {
      _mapsRepository.updateNodePosition(nodeId: nodeId, x: next.dx, y: next.dy);
    });
  }

  Future<void> _togglePin(MapModel map) async {
    try {
      await _mapsRepository.updatePinned(mapId: map.id, isPinned: !map.isPinned);
      _reloadMaps();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update map pin.')),
      );
    }
  }

  Future<void> _signOut(BuildContext context) async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error logging out: $error'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  String _relativeTime(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime.toLocal());
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inDays < 1) return '${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
    if (diff.inDays == 1) return 'yesterday';
    return '${diff.inDays} days ago';
  }

  @override
  Widget build(BuildContext context) {
    const Color darkCanvas = Color(0xFF1A1918);
    const Color darkPanel = Color(0xFF1F1F22);
    const Color primaryPurple = Color(0xFFC8BCF6);
    const Color textGrey = Color(0xFFC0BFBD);

    final currentBrightness = Theme.of(context).brightness;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: currentBrightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: darkCanvas,
        drawer: Drawer(
          backgroundColor: darkPanel,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 24, 24, 16),
                  child: Row(
                    children: [
                      Icon(Icons.account_tree_rounded, color: primaryPurple, size: 32),
                      SizedBox(width: 16),
                      Text('NEXUS', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: 2)),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen()));
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: primaryPurple.withValues(alpha: 0.2),
                          child: const Text('N', style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 16),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('User', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                              Text('View Profile', style: TextStyle(color: textGrey, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(color: Colors.white12, endIndent: 24, indent: 24),
                _buildDrawerItem(Icons.search, 'Search...', textGrey),
                _buildDrawerItem(Icons.home_outlined, 'Dashboard', textGrey),
                ListTile(
                  leading: const Icon(Icons.edit_document, color: textGrey),
                  title: const Text('Notes Workspace', style: TextStyle(color: textGrey)),
                  onTap: () {
                    Navigator.pop(context);
                    final navigator = Navigator.of(context);
                    Future.delayed(const Duration(milliseconds: 250), () async {
                      if (!mounted) return;
                      await navigator.push(PageRouteBuilder(
                        pageBuilder: (context, animation, secondaryAnimation) => const NotesDirectoryScreen(),
                        transitionDuration: Duration.zero,
                        reverseTransitionDuration: Duration.zero,
                      ));
                      if (!mounted) return;
                      _reloadMaps();
                    });
                  },
                ),
                _buildDrawerItem(Icons.notifications_none, 'Notifications', textGrey),
                _buildDrawerItem(Icons.inventory_2_outlined, 'Junk Drawer', textGrey),
                const Spacer(),
                const Divider(color: Colors.white12, endIndent: 24, indent: 24),
                _buildDrawerItem(Icons.settings_outlined, 'Settings', textGrey),
                ListTile(
                  leading: const Icon(Icons.logout, color: textGrey),
                  title: const Text('Logout', style: TextStyle(color: textGrey)),
                  onTap: () => _signOut(context),
                ),
              ],
            ),
          ),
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
                  image: DecorationImage(image: AssetImage('assets/grid_pattern.png'), repeat: ImageRepeat.repeat, opacity: 0.05),
                ),
                child: FutureBuilder<_MapCanvasData>(
                  future: _mapCanvasFuture,
                  builder: (context, snapshot) {
                    if (_selectedMapId == null) {
                      return _buildMainGraphLayer();
                    }
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const Center(child: Text('Failed to load map canvas', style: TextStyle(color: Colors.redAccent)));
                    }
                    final data = snapshot.data;
                    if (data == null || data.nodes.isEmpty) {
                      return const Center(child: Text('This map has no nodes yet.', style: TextStyle(color: Colors.white30, fontSize: 20)));
                    }

                    return Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _MapEdgesPainter(positions: _nodePositions, edges: data.edges),
                          ),
                        ),
                        ...data.nodes.map((node) {
                          final pos = _nodePositions[node.id] ?? const Offset(_canvasSize / 2, _canvasSize / 2);
                          return Positioned(
                            left: pos.dx - _nodeRadius,
                            top: pos.dy - _nodeRadius,
                            child: _GraphNode(
                              node: node,
                              radius: _nodeRadius,
                              onTap: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(node.label)),
                                );
                              },
                              onPanUpdate: (delta) => _handleNodeDrag(node.id, delta),
                            ),
                          );
                        }),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (_isDashboardOpen)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                bottom: 500,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => setState(() => _isDashboardOpen = false),
                  child: const SizedBox.expand(),
                ),
              ),
            _buildDashboardOverlay(darkPanel, primaryPurple, textGrey),
            if (_selectedMapId != null)
              Positioned(
                top: 86,
                left: 16,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    '${_selectedMapTitle ?? 'Selected Map'} - nodes: $_loadedNodeCount - edges: $_loadedEdgeCount${_canvasStatus == null ? '' : ' - $_canvasStatus'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Builder(
                        builder: (context) => IconButton(icon: const Icon(Icons.menu, color: Colors.white), onPressed: () => Scaffold.of(context).openDrawer()),
                      ),
                      Text(_selectedMapId == null ? 'Nexus Workspace' : 'Map Canvas', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      IconButton(
                        icon: const Icon(Icons.dashboard_rounded, color: Colors.white),
                        onPressed: () {
                          if (_selectedMapId == null) return;
                          setState(() {
                            _selectedMapId = null;
                            _selectedMapTitle = null;
                            _mapCanvasFuture = null;
                            _loadedNodeCount = 0;
                            _loadedEdgeCount = 0;
                            _canvasStatus = null;
                            _transformController.value = Matrix4.identity();
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 32,
              left: 24,
              right: 24,
              child: Container(
                height: 64,
                decoration: BoxDecoration(
                  color: darkPanel,
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.5),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.view_agenda_rounded,
                        color: _isDashboardOpen ? primaryPurple : textGrey,
                      ),
                      onPressed: () {
                        final willOpen = !_isDashboardOpen;
                        if (willOpen) {
                          _reloadMaps();
                        }
                        setState(() => _isDashboardOpen = willOpen);
                      },
                      tooltip: 'Toggle Dashboard',
                    ),
                    GestureDetector(
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('AI Creation Node Triggered'),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: primaryPurple,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.auto_awesome, color: darkCanvas, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'Ask AI',
                              style: TextStyle(
                                color: darkCanvas,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.folder_copy_outlined,
                        color: textGrey,
                      ),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Junk Drawer Opened')),
                        );
                      },
                      tooltip: 'Junk Drawer',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardOverlay(Color darkPanel, Color primaryPurple, Color textGrey) {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      bottom: _isDashboardOpen ? 0 : -600,
      left: 0,
      right: 0,
      height: 500,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            color: darkPanel.withValues(alpha: 0.85),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 100),
            child: FutureBuilder<List<MapModel>>(
              future: _mapsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const LoadingView(message: 'Loading maps...');
                if (snapshot.hasError) return ErrorView(message: 'Failed to load maps.', onRetry: _reloadMaps);
                final maps = snapshot.data ?? [];
                if (maps.isEmpty) {
                  return const EmptyState(message: 'No maps yet. Generate your first map from a note.', icon: Icons.account_tree_outlined);
                }
                final pinnedMaps = maps.where((m) => m.isPinned).toList();
                final recentMaps = maps.where((m) => !m.isPinned).toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)))),
                    const SizedBox(height: 24),
                    const Text('Pinned Maps', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    if (pinnedMaps.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16.0),
                        child: Text('No maps pinned yet.', style: TextStyle(color: textGrey.withValues(alpha: 0.5))),
                      )
                    else
                      Column(
                        children: pinnedMaps
                            .map((map) => ListTile(
                                  leading: Icon(Icons.account_tree_rounded, color: primaryPurple),
                                  title: Text(map.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                  subtitle: Text(_relativeTime(map.updatedAt), style: TextStyle(color: textGrey.withValues(alpha: 0.7), fontSize: 12)),
                                  onTap: () => _openMap(map),
                                  trailing: IconButton(icon: Icon(Icons.push_pin_rounded, color: primaryPurple), onPressed: () => _togglePin(map)),
                                ))
                            .toList(),
                      ),
                    const SizedBox(height: 24),
                    const Text('Recent Maps', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: recentMaps.length,
                        itemBuilder: (context, index) {
                          final map = recentMaps[index];
                          return SizedBox(
                            width: 170,
                            child: Card(
                              color: Colors.white.withValues(alpha: 0.04),
                              child: InkWell(
                                onTap: () => _openMap(map),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Icon(Icons.description_outlined, color: textGrey),
                                          IconButton(
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(),
                                            icon: Icon(
                                              map.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                                              color: map.isPinned ? primaryPurple : textGrey,
                                              size: 20,
                                            ),
                                            onPressed: () => _togglePin(map),
                                          ),
                                        ],
                                      ),
                                      const Spacer(),
                                      Text(map.title, style: const TextStyle(color: Colors.white), maxLines: 2, overflow: TextOverflow.ellipsis),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainGraphLayer() {
    return StreamBuilder<List<NoteModel>>(
      stream: _notesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return const Center(
            child: Text(
              'Failed to load notes graph.',
              style: TextStyle(color: Colors.redAccent),
            ),
          );
        }

        final notes = snapshot.data ?? const <NoteModel>[];
        if (notes.isEmpty) {
          return const Center(
            child: Text(
              'Create a note to start your graph.',
              style: TextStyle(color: Colors.white30, fontSize: 20),
            ),
          );
        }

        final positions = _syncMainGraphPositions(notes);
        final showLabels = _currentScale >= 0.85;
        final sorted = [...notes]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MainGraphEdgesPainter(
                  noteIds: sorted.map((note) => note.id).toList(),
                  positions: positions,
                ),
              ),
            ),
            ...sorted.map((note) {
              final pos = positions[note.id]!;
              return Positioned(
                left: pos.dx - _nodeRadius,
                top: pos.dy - _nodeRadius,
                child: _MainGraphNode(
                  title: note.title.trim().isEmpty ? 'Untitled Note' : note.title,
                  radius: _nodeRadius,
                  showLabel: showLabels,
                  onPanUpdate: (delta) => _dragMainNode(note.id, delta),
                  onTap: () async {
                    await Navigator.push(
                      context,
                      PageRouteBuilder(
                        transitionDuration: Duration.zero,
                        reverseTransitionDuration: Duration.zero,
                        pageBuilder: (context, animation, secondaryAnimation) =>
                            NoteEditorScreen(note: note),
                      ),
                    );
                    _reloadMaps();
                  },
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _buildDrawerItem(IconData icon, String title, Color color) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color)),
      onTap: () {},
    );
  }
}

class _MapCanvasData {
  const _MapCanvasData({
    required this.nodes,
    required this.edges,
    required this.positions,
  });

  final List<MapNodeModel> nodes;
  final List<MapEdgeModel> edges;
  final Map<String, Offset> positions;
}

class _MainGraphNode extends StatelessWidget {
  const _MainGraphNode({
    required this.title,
    required this.radius,
    required this.showLabel,
    required this.onPanUpdate,
    required this.onTap,
  });

  final String title;
  final double radius;
  final bool showLabel;
  final ValueChanged<Offset> onPanUpdate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onPanUpdate: (d) => onPanUpdate(d.delta),
      child: SizedBox(
        width: showLabel ? 220 : radius * 2,
        height: 36,
        child: Row(
          children: [
            Container(
              width: radius * 2,
              height: radius * 2,
              decoration: const BoxDecoration(
                color: Color(0xFFD0D0D0),
                shape: BoxShape.circle,
              ),
            ),
            if (showLabel) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFDDDDDD), fontSize: 14),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MainGraphEdgesPainter extends CustomPainter {
  const _MainGraphEdgesPainter({
    required this.noteIds,
    required this.positions,
  });

  final List<String> noteIds;
  final Map<String, Offset> positions;

  @override
  void paint(Canvas canvas, Size size) {
    if (noteIds.length < 2) return;

    final paint = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    for (var i = 1; i < noteIds.length; i++) {
      final from = positions[noteIds[i - 1]];
      final to = positions[noteIds[i]];
      if (from == null || to == null) continue;
      canvas.drawLine(from, to, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MainGraphEdgesPainter oldDelegate) {
    return oldDelegate.noteIds != noteIds || oldDelegate.positions != positions;
  }
}

class _GraphNode extends StatelessWidget {
  const _GraphNode({
    required this.node,
    required this.radius,
    required this.onTap,
    required this.onPanUpdate,
  });

  final MapNodeModel node;
  final double radius;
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
              decoration: const BoxDecoration(color: Color(0xFFC8BCF6), shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white24),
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

