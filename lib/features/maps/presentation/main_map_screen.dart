import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/core/config/ai_config.dart';
import 'package:nexus/features/maps/data/map_edge_model.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/map_node_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/main_graph_screen.dart';
import 'package:nexus/features/maps/presentation/map_canvas_data.dart';
import 'package:nexus/features/maps/presentation/note_detail_graph_screen.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/presentation/note_editor_screen.dart';
import 'package:nexus/features/notes/presentation/notes_directory_screen.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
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
  final _profileRepository = const ProfileRepository();
  final TransformationController _transformController =
      TransformationController();

  bool _isDashboardOpen = false;
  String? _selectedMapId;
  String? _selectedMapTitle;
  Future<MapCanvasData>? _mapCanvasFuture;
  Map<String, Offset> _nodePositions = const {};
  int _loadedNodeCount = 0;
  int _loadedEdgeCount = 0;
  String? _canvasStatus;
  double _currentScale = 1.0;
  Timer? _persistDebounce;
  StreamSubscription<AuthState>? _authSubscription;

  late Future<List<MapModel>> _mapsFuture;
  late Future<ProfileModel?> _profileFuture;
  late Future<_WorkspaceStatusSnapshot> _statusFuture;
  late Stream<List<NoteModel>> _notesStream;
  Map<String, Offset> _mainGraphPositions = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mapsFuture = _mapsRepository.fetchMaps();
    _profileFuture = _profileRepository.loadCurrentProfile();
    _statusFuture = _loadWorkspaceStatus();
    _notesStream = _buildNotesStream();
    _transformController.value = Matrix4.identity();
    _transformController.addListener(_onTransformChanged);
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      _,
    ) {
      if (!mounted) return;
      _reloadMaps();
    });
  }

  @override
  void dispose() {
    _persistDebounce?.cancel();
    _authSubscription?.cancel();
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
      _profileFuture = _profileRepository.loadCurrentProfile();
      _statusFuture = _loadWorkspaceStatus();
      _notesStream = _buildNotesStream();
    });
  }

  Future<void> _openNotesWorkspace() async {
    await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const NotesDirectoryScreen(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
    if (!mounted) return;
    _reloadMaps();
  }

  Future<void> _openNewNote() async {
    await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const NoteEditorScreen(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
    if (!mounted) return;
    _reloadMaps();
  }

  void _returnToWorkspace({bool openDashboard = false}) {
    setState(() {
      _mapsFuture = _mapsRepository.fetchMaps();
      _profileFuture = _profileRepository.loadCurrentProfile();
      _notesStream = _buildNotesStream();
      _selectedMapId = null;
      _selectedMapTitle = null;
      _mapCanvasFuture = null;
      _loadedNodeCount = 0;
      _loadedEdgeCount = 0;
      _canvasStatus = null;
      _isDashboardOpen = openDashboard;
      _transformController.value = Matrix4.identity();
    });
  }

  Future<void> _openProfile() async {
    await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const ProfileScreen(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
    if (!mounted) return;
    setState(() {
      _profileFuture = _profileRepository.loadCurrentProfile();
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
        .map((rows) {
          final filtered = rows
              .cast<Map<String, dynamic>>()
              .where(
                (row) =>
                    row['owner_id'] == user.id && row['archived_at'] == null,
              )
              .map(NoteModel.fromMap)
              .toList();
          filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          return filtered;
        });
  }

  void _onTransformChanged() {
    final nextScale = _transformController.value.getMaxScaleOnAxis();
    if ((nextScale - _currentScale).abs() < 0.02) return;
    if (!mounted) return;
    setState(() {
      _currentScale = nextScale;
    });
  }

  Future<_StatusIndicatorState> _checkSupabaseReachability() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return const _StatusIndicatorState(
        label: 'Signed out',
        tone: _IndicatorTone.warning,
      );
    }

    try {
      await Supabase.instance.client
          .from('profiles')
          .select('id')
          .eq('id', user.id)
          .maybeSingle();
      return const _StatusIndicatorState(
        label: 'Reachable',
        tone: _IndicatorTone.success,
      );
    } catch (_) {
      return const _StatusIndicatorState(
        label: 'Unavailable',
        tone: _IndicatorTone.error,
      );
    }
  }

  Future<_StatusIndicatorState> _checkBackendReachability() async {
    if (!AiConfig.isConfigured) {
      return const _StatusIndicatorState(
        label: 'Not configured',
        tone: _IndicatorTone.warning,
      );
    }

    final client = HttpClient();
    try {
      final request = await client.getUrl(
        Uri.parse('${AiConfig.baseUrl}/health'),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 4),
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return const _StatusIndicatorState(
          label: 'Reachable',
          tone: _IndicatorTone.success,
        );
      }

      return _StatusIndicatorState(
        label: 'HTTP ${response.statusCode}',
        tone: _IndicatorTone.error,
      );
    } catch (_) {
      return const _StatusIndicatorState(
        label: 'Unavailable',
        tone: _IndicatorTone.error,
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<_WorkspaceStatusSnapshot> _loadWorkspaceStatus() async {
    final session = Supabase.instance.client.auth.currentSession;
    final sessionState = session == null
        ? const _StatusIndicatorState(
            label: 'No session',
            tone: _IndicatorTone.error,
          )
        : const _StatusIndicatorState(
            label: 'Active',
            tone: _IndicatorTone.success,
          );

    final checks = await Future.wait<_StatusIndicatorState>([
      _checkSupabaseReachability(),
      _checkBackendReachability(),
    ]);

    return _WorkspaceStatusSnapshot(
      session: sessionState,
      supabase: checks[0],
      backend: checks[1],
    );
  }

  Map<String, Offset> _buildMainGraphPositions(List<NoteModel> notes) {
    if (notes.isEmpty) return const {};

    final viewport = MediaQuery.sizeOf(context);
    final center = Offset(viewport.width / 2, viewport.height / 2 + 60);
    final maxRadius = math.min(viewport.width, viewport.height) * 0.28;

    final sorted = [...notes]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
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
      _mainGraphPositions = {..._mainGraphPositions, noteId: next};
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

    future
        .then((data) {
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
        })
        .catchError((_) {
          if (!mounted) return;
          setState(() {
            _canvasStatus = 'Failed to load selected map.';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to open selected map.')),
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

  Future<void> _togglePin(MapModel map) async {
    try {
      await _mapsRepository.updatePinned(
        mapId: map.id,
        isPinned: !map.isPinned,
      );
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
          SnackBar(
            content: Text('Error logging out: $error'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  String _relativeTime(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime.toLocal());
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inDays < 1) {
      return '${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
    }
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
      value: currentBrightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: darkCanvas,
        drawer: Drawer(
          backgroundColor: darkPanel,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.account_tree_rounded,
                              color: primaryPurple,
                              size: 32,
                            ),
                            SizedBox(width: 16),
                            Text(
                              'NEXUS',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        FutureBuilder<ProfileModel?>(
                          future: _profileFuture,
                          builder: (context, snapshot) {
                            final profile = snapshot.data;
                            final avatarUrl = profile?.avatarUrl?.trim();
                            final hasRemoteImage =
                                avatarUrl != null && avatarUrl.isNotEmpty;

                            return FutureBuilder<_WorkspaceStatusSnapshot>(
                              future: _statusFuture,
                              builder: (context, statusSnapshot) {
                                final status =
                                    statusSnapshot.data ??
                                    const _WorkspaceStatusSnapshot(
                                      session: _StatusIndicatorState(
                                        label: 'Unavailable',
                                        tone: _IndicatorTone.error,
                                      ),
                                      supabase: _StatusIndicatorState(
                                        label: 'Unavailable',
                                        tone: _IndicatorTone.error,
                                      ),
                                      backend: _StatusIndicatorState(
                                        label: 'Unavailable',
                                        tone: _IndicatorTone.error,
                                      ),
                                    );

                                return InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () async {
                                    Navigator.pop(context);
                                    await Future<void>.delayed(
                                      const Duration(milliseconds: 250),
                                    );
                                    if (!mounted) return;
                                    await _openProfile();
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.04,
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: Colors.white12),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            CircleAvatar(
                                              radius: 26,
                                              backgroundColor: primaryPurple
                                                  .withValues(alpha: 0.2),
                                              backgroundImage: hasRemoteImage
                                                  ? NetworkImage(avatarUrl)
                                                  : null,
                                              child: hasRemoteImage
                                                  ? null
                                                  : Text(
                                                      profile?.initials ?? 'N',
                                                      style: const TextStyle(
                                                        color: primaryPurple,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                            ),
                                            const SizedBox(width: 16),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    profile?.effectiveDisplayName ??
                                                        'User',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 16,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    profile?.email ??
                                                        'View profile',
                                                    style: const TextStyle(
                                                      color: textGrey,
                                                      fontSize: 12,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            const Icon(
                                              Icons.chevron_right_rounded,
                                              color: textGrey,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 16),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.03,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            border: Border.all(
                                              color: Colors.white10,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'Workspace Status',
                                                style: TextStyle(
                                                  color: textGrey,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.8,
                                                ),
                                              ),
                                              const SizedBox(height: 10),
                                              _StatusStrip(
                                                textGrey: textGrey,
                                                crossAxisCount: 1,
                                                showTitle: false,
                                                items: [
                                                  _StatusPresentationItem(
                                                    title: 'Session',
                                                    state: status.session,
                                                  ),
                                                  _StatusPresentationItem(
                                                    title: 'Supabase',
                                                    state: status.supabase,
                                                  ),
                                                  _StatusPresentationItem(
                                                    title: 'Backend',
                                                    state: status.backend,
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Tap the profile card to view or edit your account details.',
                          style: TextStyle(color: textGrey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(color: Colors.white12, endIndent: 24, indent: 24),
                ListTile(
                  leading: const Icon(Icons.logout, color: textGrey),
                  title: const Text(
                    'Logout',
                    style: TextStyle(color: textGrey),
                  ),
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
                  image: DecorationImage(
                    image: AssetImage('assets/grid_pattern.png'),
                    repeat: ImageRepeat.repeat,
                    opacity: 0.05,
                  ),
                ),
                child: _selectedMapId == null
                    ? MainGraphScreen(
                        notesStream: _notesStream,
                        syncPositions: _syncMainGraphPositions,
                        currentScale: _currentScale,
                        nodeRadius: _nodeRadius,
                        onNodeDrag: _dragMainNode,
                        onNoteTap: (note) async {
                          await Navigator.push(
                            context,
                            PageRouteBuilder(
                              transitionDuration: Duration.zero,
                              reverseTransitionDuration: Duration.zero,
                              pageBuilder:
                                  (context, animation, secondaryAnimation) =>
                                      NoteEditorScreen(note: note),
                            ),
                          );
                          _reloadMaps();
                        },
                      )
                    : NoteDetailGraphScreen(
                        selectedMapId: _selectedMapId,
                        mapCanvasFuture: _mapCanvasFuture,
                        nodePositions: _nodePositions,
                        canvasSize: _canvasSize,
                        onNodeDrag: _handleNodeDrag,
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Builder(
                        builder: (context) => IconButton(
                          icon: const Icon(Icons.menu, color: Colors.white),
                          onPressed: () => Scaffold.of(context).openDrawer(),
                        ),
                      ),
                      Text(
                        _selectedMapId == null
                            ? 'Nexus Workspace'
                            : 'Map Canvas',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.dashboard_rounded,
                          color: Colors.white,
                        ),
                        onPressed: () {
                          if (_selectedMapId == null) return;
                          _returnToWorkspace();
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
                        _openNewNote();
                      },
                      behavior: HitTestBehavior.opaque,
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
                            Icon(
                              Icons.edit_note_rounded,
                              color: darkCanvas,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'New Note',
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
                      onPressed: _openNotesWorkspace,
                      tooltip: 'Open Notes Directory',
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

  Widget _buildDashboardOverlay(
    Color darkPanel,
    Color primaryPurple,
    Color textGrey,
  ) {
    final overlayHeight = math.min(
      440.0,
      MediaQuery.sizeOf(context).height * 0.48,
    );

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      bottom: _isDashboardOpen ? 0 : -600,
      left: 0,
      right: 0,
      height: overlayHeight,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            color: darkPanel.withValues(alpha: 0.85),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 92),
            child: FutureBuilder<List<MapModel>>(
              future: _mapsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LoadingView(message: 'Loading maps...');
                }
                if (snapshot.hasError) {
                  return ErrorView(
                    message: 'Failed to load maps.',
                    onRetry: _reloadMaps,
                  );
                }
                final maps = snapshot.data ?? [];
                if (maps.isEmpty) {
                  return const EmptyState(
                    message:
                        'No maps yet. Generate your first map from a note.',
                    icon: Icons.account_tree_outlined,
                  );
                }
                final pinnedMaps = maps.where((m) => m.isPinned).toList();
                final recentMaps = maps.where((m) => !m.isPinned).toList();
                return LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                              child: Container(
                                width: 40,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: Colors.white24,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            const Text(
                              'Pinned Maps',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (pinnedMaps.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16.0,
                                ),
                                child: Text(
                                  'No maps pinned yet.',
                                  style: TextStyle(
                                    color: textGrey.withValues(alpha: 0.5),
                                  ),
                                ),
                              )
                            else
                              Column(
                                children: pinnedMaps
                                    .map(
                                      (map) => ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        minVerticalPadding: 8,
                                        leading: Icon(
                                          Icons.account_tree_rounded,
                                          color: primaryPurple,
                                        ),
                                        title: Text(
                                          map.title,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          _relativeTime(map.updatedAt),
                                          style: TextStyle(
                                            color: textGrey.withValues(
                                              alpha: 0.7,
                                            ),
                                            fontSize: 12,
                                          ),
                                        ),
                                        onTap: () => _openMap(map),
                                        trailing: IconButton(
                                          icon: Icon(
                                            Icons.push_pin_rounded,
                                            color: primaryPurple,
                                          ),
                                          onPressed: () => _togglePin(map),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                            const SizedBox(height: 24),
                            const Text(
                              'Recent Maps',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 92,
                              child: ListView.builder(
                                scrollDirection: Axis.horizontal,
                                itemCount: recentMaps.length,
                                itemBuilder: (context, index) {
                                  final map = recentMaps[index];
                                  return SizedBox(
                                    width: 168,
                                    child: Card(
                                      margin: EdgeInsets.only(
                                        right: index == recentMaps.length - 1
                                            ? 0
                                            : 12,
                                      ),
                                      color: Colors.white.withValues(
                                        alpha: 0.04,
                                      ),
                                      child: InkWell(
                                        onTap: () => _openMap(map),
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            12,
                                            10,
                                            12,
                                            10,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Icon(
                                                    Icons.description_outlined,
                                                    color: textGrey,
                                                    size: 18,
                                                  ),
                                                  IconButton(
                                                    padding: EdgeInsets.zero,
                                                    constraints:
                                                        const BoxConstraints(),
                                                    icon: Icon(
                                                      map.isPinned
                                                          ? Icons
                                                                .push_pin_rounded
                                                          : Icons
                                                                .push_pin_outlined,
                                                      color: map.isPinned
                                                          ? primaryPurple
                                                          : textGrey,
                                                      size: 18,
                                                    ),
                                                    onPressed: () =>
                                                        _togglePin(map),
                                                  ),
                                                ],
                                              ),
                                              const Spacer(),
                                              Text(
                                                map.title,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                ),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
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
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

enum _IndicatorTone { success, warning, error }

class _StatusIndicatorState {
  const _StatusIndicatorState({required this.label, required this.tone});

  final String label;
  final _IndicatorTone tone;
}

class _WorkspaceStatusSnapshot {
  const _WorkspaceStatusSnapshot({
    required this.session,
    required this.supabase,
    required this.backend,
  });

  final _StatusIndicatorState session;
  final _StatusIndicatorState supabase;
  final _StatusIndicatorState backend;
}

class _StatusPresentationItem {
  const _StatusPresentationItem({required this.title, required this.state});

  final String title;
  final _StatusIndicatorState state;
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({
    required this.textGrey,
    required this.items,
    this.crossAxisCount = 3,
    this.showTitle = true,
  });

  final Color textGrey;
  final List<_StatusPresentationItem> items;
  final int crossAxisCount;
  final bool showTitle;

  Color _toneColor(_IndicatorTone tone) {
    switch (tone) {
      case _IndicatorTone.success:
        return const Color(0xFF68D391);
      case _IndicatorTone.warning:
        return const Color(0xFFF6D365);
      case _IndicatorTone.error:
        return const Color(0xFFFC8181);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tiles = items
        .map(
          (item) => Container(
            margin: EdgeInsets.only(
              right: crossAxisCount == 1 || item == items.last ? 0 : 10,
              bottom: crossAxisCount == 1 && item != items.last ? 10 : 0,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    color: textGrey.withValues(alpha: 0.72),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _toneColor(item.state.tone),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.state.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Text(
            'Workspace Status',
            style: TextStyle(
              color: textGrey.withValues(alpha: 0.85),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        if (showTitle) const SizedBox(height: 10),
        if (crossAxisCount == 1)
          Column(children: tiles)
        else
          Row(children: tiles.map((tile) => Expanded(child: tile)).toList()),
      ],
    );
  }
}
