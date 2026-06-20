import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/core/config/ai_config.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/generated_map_screen.dart';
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
  static const double _nodeRadius = 10;
  static const double _mainFitNodeWidth = 174;
  static const double _mainFitNodeHeight = 32;
  static const double _mainFitPadding = 44;
  static const double _mainMinReadableScale = 0.68;
  static const double _mainTopPanelReserve = 150;
  static const double _mainBottomPanelReserve = 148;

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
  String? _selectedMainNoteId;
  Timer? _persistDebounce;
  StreamSubscription<AuthState>? _authSubscription;

  late Future<List<MapModel>> _mapsFuture;
  late Future<ProfileModel?> _profileFuture;
  late Future<_WorkspaceStatusSnapshot> _statusFuture;
  late Stream<List<NoteModel>> _notesStream;
  Map<String, Offset> _mainGraphPositions = const {};
  String? _mainGraphFitSignature;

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

  void _toggleDashboard() {
    final willOpen = !_isDashboardOpen;
    if (willOpen) {
      _reloadMaps();
    }
    setState(() {
      _isDashboardOpen = willOpen;
    });
  }

  Route<T> _buildWorkspaceRoute<T>(Widget child) {
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => child,
      transitionDuration: const Duration(milliseconds: 240),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.02),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _openNotesWorkspace() async {
    await Navigator.push(
      context,
      _buildWorkspaceRoute(const NotesDirectoryScreen()),
    );
    if (!mounted) return;
    _reloadMaps();
  }

  Future<void> _openNewNote() async {
    await Navigator.push(
      context,
      _buildWorkspaceRoute(const NoteEditorScreen()),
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
      _selectedMainNoteId = null;
      _mainGraphFitSignature = null;
      _mapCanvasFuture = null;
      _loadedNodeCount = 0;
      _loadedEdgeCount = 0;
      _canvasStatus = null;
      _isDashboardOpen = openDashboard;
      _transformController.value = Matrix4.identity();
    });
  }

  Future<void> _openProfile() async {
    await Navigator.push(context, _buildWorkspaceRoute(const ProfileScreen()));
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
    final fieldWidth = math.min(
      _canvasSize - 160,
      math.max(viewport.width + 520, viewport.width * 1.55),
    );
    final fieldHeight = math.min(
      _canvasSize - 260,
      math.max(viewport.height + 420, viewport.height * 1.34),
    );
    final center = Offset(90 + fieldWidth * 0.43, 150 + fieldHeight * 0.36);
    final maxRadius = math.min(fieldWidth, fieldHeight) * 0.31;

    final sorted = [...notes]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final positions = <String, Offset>{};

    for (var i = 0; i < sorted.length; i++) {
      final note = sorted[i];
      final t = i / math.max(1, sorted.length - 1);
      final angle = (i * 2.3999632297);
      final radius = 54 + (maxRadius * math.sqrt(t));
      positions[note.id] = _clampMainGraphPosition(
        Offset(
          center.dx + (radius * math.cos(angle)),
          center.dy + (radius * math.sin(angle)),
        ),
      );
    }

    return positions;
  }

  Map<String, Offset> _syncMainGraphPositions(List<NoteModel> notes) {
    final seeded = _buildMainGraphPositions(notes);
    final signature = _mainGraphSignature(notes);
    if (_mainGraphPositions.isEmpty) {
      _mainGraphPositions = seeded;
      _scheduleMainGraphFit(signature, _mainGraphPositions);
      return _mainGraphPositions;
    }

    final next = <String, Offset>{};
    for (final note in notes) {
      next[note.id] = _mainGraphPositions[note.id] ?? seeded[note.id]!;
    }
    if (_selectedMainNoteId != null && !next.containsKey(_selectedMainNoteId)) {
      _selectedMainNoteId = null;
    }
    _mainGraphPositions = next;
    _scheduleMainGraphFit(signature, _mainGraphPositions);
    return _mainGraphPositions;
  }

  String _mainGraphSignature(List<NoteModel> notes) {
    final ids = notes.map((note) => note.id).toList()..sort();
    return ids.join('|');
  }

  void _scheduleMainGraphFit(String signature, Map<String, Offset> positions) {
    if (_mainGraphFitSignature == signature || positions.isEmpty) return;
    _mainGraphFitSignature = signature;
    final snapshot = Map<String, Offset>.from(positions);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selectedMapId != null) return;
      _fitMainGraphToView(snapshot);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _selectedMapId != null) return;
        _fitMainGraphToView(snapshot);
      });
    });
  }

  void _fitMainGraphToView(Map<String, Offset> positions) {
    if (positions.isEmpty) {
      _transformController.value = Matrix4.identity();
      return;
    }

    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final viewWidth = math.max(1.0, screenSize.width);
    final topReserve = mediaQuery.padding.top + _mainTopPanelReserve;
    final bottomReserve = mediaQuery.padding.bottom + _mainBottomPanelReserve;
    final usableHeight = math.max(
      1.0,
      screenSize.height - topReserve - bottomReserve,
    );
    final bounds = _mainGraphPositionBounds(positions);
    final graphWidth = math.max(bounds.width, _mainFitNodeWidth);
    final graphHeight = math.max(bounds.height, _mainFitNodeHeight);
    final fitScale = math.min(
      1.0,
      math.min(
        (viewWidth - (_mainFitPadding * 2)) / graphWidth,
        (usableHeight - (_mainFitPadding * 2)) / graphHeight,
      ),
    );
    final scale = fitScale.clamp(_mainMinReadableScale, 1.0).toDouble();
    final graphCenter = bounds.center;
    final targetCenter = Offset(viewWidth / 2, topReserve + usableHeight / 2);

    _transformController.value = Matrix4.identity()
      ..translateByDouble(
        targetCenter.dx - (graphCenter.dx * scale),
        targetCenter.dy - (graphCenter.dy * scale),
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }

  Rect _mainGraphPositionBounds(Map<String, Offset> positions) {
    final first = positions.values.first;
    var minX = first.dx - _nodeRadius;
    var minY = first.dy - _nodeRadius;
    var maxX = first.dx - _nodeRadius + _mainFitNodeWidth;
    var maxY = first.dy - _nodeRadius + _mainFitNodeHeight;

    for (final position in positions.values.skip(1)) {
      minX = math.min(minX, position.dx - _nodeRadius);
      minY = math.min(minY, position.dy - _nodeRadius);
      maxX = math.max(maxX, position.dx - _nodeRadius + _mainFitNodeWidth);
      maxY = math.max(maxY, position.dy - _nodeRadius + _mainFitNodeHeight);
    }

    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  Offset _clampMainGraphPosition(Offset position) {
    return Offset(
      position.dx.clamp(_nodeRadius, _canvasSize - _mainFitNodeWidth),
      position.dy.clamp(_nodeRadius, _canvasSize - _mainFitNodeHeight),
    );
  }

  void _focusMainNode(String noteId) {
    if (_selectedMainNoteId == noteId) return;
    setState(() {
      _selectedMainNoteId = noteId;
    });
  }

  void _dragMainNode(String noteId, Offset delta) {
    final current = _mainGraphPositions[noteId];
    if (current == null) return;

    final next = Offset(
      (current.dx + delta.dx).clamp(
        _nodeRadius,
        _canvasSize - _mainFitNodeWidth,
      ),
      (current.dy + delta.dy).clamp(
        _nodeRadius,
        _canvasSize - _mainFitNodeHeight,
      ),
    );

    setState(() {
      _selectedMainNoteId = noteId;
      _mainGraphPositions = {..._mainGraphPositions, noteId: next};
    });
  }

  Future<void> _openMap(MapModel map) async {
    await Navigator.push(
      context,
      _buildWorkspaceRoute(GeneratedMapScreen(map: map)),
    );
    if (!mounted) return;
    _reloadMaps();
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
      _showWorkspaceMessage('Could not update the map pin.', isError: true);
    }
  }

  void _showWorkspaceMessage(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: Duration(milliseconds: isError ? 2200 : 1400),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 110),
        backgroundColor: isError
            ? const Color(0xFF7A2D35)
            : const Color(0xFF26262B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Future<void> _confirmDeleteMap(MapModel map) async {
    final title = map.title.trim().isEmpty ? 'Generated Node Map' : map.title;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1F1F22),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: const BorderSide(color: Colors.white10),
          ),
          icon: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.redAccent.withValues(alpha: 0.24),
              ),
            ),
            child: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
            ),
          ),
          title: const Text(
            'Delete map?',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'This removes "$title" and its generated nodes and links. The source note stays unchanged.',
            style: TextStyle(
              color: const Color(0xFFC0BFBD).withValues(alpha: 0.88),
              fontSize: 14,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await _mapsRepository.deleteMap(map.id);
      if (!mounted) return;
      if (_selectedMapId == map.id) {
        _returnToWorkspace(openDashboard: true);
      } else {
        _reloadMaps();
      }
      _showWorkspaceMessage('Map removed from the workspace.');
    } catch (_) {
      if (!mounted) return;
      _showWorkspaceMessage('Could not delete the map.', isError: true);
    }
  }

  Widget _buildMapActionsButton(
    MapModel map, {
    required Color primaryPurple,
    required Color textGrey,
  }) {
    return PopupMenuButton<String>(
      tooltip: 'Map actions',
      color: const Color(0xFF242326),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      padding: EdgeInsets.zero,
      icon: Icon(Icons.more_horiz_rounded, color: textGrey, size: 20),
      onSelected: (value) {
        if (value == 'pin') {
          _togglePin(map);
          return;
        }
        if (value == 'delete') {
          _confirmDeleteMap(map);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'pin',
          child: Row(
            children: [
              Icon(
                map.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                color: primaryPurple,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(
                map.isPinned ? 'Unpin map' : 'Pin map',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'delete',
          child: Row(
            children: [
              Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
                size: 18,
              ),
              SizedBox(width: 10),
              Text('Delete map', style: TextStyle(color: Colors.redAccent)),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _signOut(BuildContext context) async {
    final accountEmail =
        Supabase.instance.client.auth.currentUser?.email?.trim() ?? '';
    final shouldSignOut = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            decoration: BoxDecoration(
              color: const Color(0xFF1F1F22),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.34),
                  blurRadius: 22,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.24),
                    ),
                  ),
                  child: const Icon(
                    Icons.logout_rounded,
                    color: Colors.redAccent,
                    size: 24,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Leave this workspace session?',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  accountEmail.isEmpty
                      ? 'You will return to the sign-in screen. Your notes, maps, and profile remain saved in Supabase.'
                      : 'You are signed in as $accountEmail. Logging out only ends this device session. Your notes, maps, and profile remain saved in Supabase.',
                  style: const TextStyle(
                    color: Color(0xFFC0BFBD),
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.cloud_done_outlined,
                        color: Color(0xFFC8BCF6),
                        size: 18,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Everything in your workspace stays synced. You will just need to sign in again to continue.',
                          style: TextStyle(
                            color: Color(0xFFC0BFBD),
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFC8BCF6),
                      foregroundColor: const Color(0xFF1A1918),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: () => Navigator.pop(sheetContext, false),
                    child: const Text(
                      'Stay In Workspace',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: BorderSide(
                        color: Colors.redAccent.withValues(alpha: 0.36),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: () => Navigator.pop(sheetContext, true),
                    child: const Text(
                      'Log Out Now',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (shouldSignOut != true || !context.mounted) return;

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

                                return Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.04),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Workspace Summary',
                                        style: TextStyle(
                                          color: textGrey,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.9,
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 24,
                                            backgroundColor: primaryPurple
                                                .withValues(alpha: 0.18),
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
                                          const SizedBox(width: 14),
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
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 16,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  _selectedMapId == null
                                                      ? 'Workspace overview'
                                                      : 'Viewing ${_selectedMapTitle ?? 'map canvas'}',
                                                  style: const TextStyle(
                                                    color: textGrey,
                                                    fontSize: 12,
                                                    height: 1.3,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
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
                                );
                              },
                            );
                          },
                        ),
                        const SizedBox(height: 22),
                        const Text(
                          'Account',
                          style: TextStyle(
                            color: textGrey,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          splashColor: primaryPurple.withValues(alpha: 0.08),
                          hoverColor: primaryPurple.withValues(alpha: 0.04),
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.account_circle_outlined,
                            color: textGrey,
                          ),
                          title: const Text(
                            'Profile',
                            style: TextStyle(color: Colors.white),
                          ),
                          subtitle: const Text(
                            'View and edit your account details',
                            style: TextStyle(color: textGrey, fontSize: 12),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            color: textGrey,
                          ),
                          onTap: () async {
                            Navigator.pop(context);
                            await Future<void>.delayed(
                              const Duration(milliseconds: 250),
                            );
                            if (!mounted) return;
                            await _openProfile();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(color: Colors.white12, endIndent: 24, indent: 24),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  splashColor: Colors.redAccent.withValues(alpha: 0.08),
                  leading: const Icon(Icons.logout, color: textGrey),
                  title: const Text(
                    'Logout',
                    style: TextStyle(color: textGrey),
                  ),
                  onTap: () async {
                    Navigator.pop(context);
                    await Future<void>.delayed(
                      const Duration(milliseconds: 250),
                    );
                    if (!context.mounted) return;
                    await _signOut(context);
                  },
                ),
              ],
            ),
          ),
        ),
        body: Stack(
          children: [
            InteractiveViewer(
              transformationController: _transformController,
              constrained: false,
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
                        selectedNoteId: _selectedMainNoteId,
                        onNodeFocus: _focusMainNode,
                        onNodeDrag: _dragMainNode,
                        onNoteTap: (note) async {
                          _focusMainNode(note.id);
                          await Navigator.push(
                            context,
                            _buildWorkspaceRoute(NoteEditorScreen(note: note)),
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
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.18),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.08),
                      Colors.black.withValues(alpha: 0.22),
                    ],
                    stops: const [0, 0.2, 0.65, 1],
                  ),
                ),
                child: const SizedBox.expand(),
              ),
            ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.center,
                    radius: 0.95,
                    colors: [
                      primaryPurple.withValues(alpha: 0.05),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_isDashboardOpen,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  opacity: _isDashboardOpen ? 1 : 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () => setState(() => _isDashboardOpen = false),
                    child: Container(
                      color: Colors.black.withValues(alpha: 0.18),
                    ),
                  ),
                ),
              ),
            ),
            _buildDashboardOverlay(darkPanel, primaryPurple, textGrey),
            Positioned(
              top: 86,
              left: 16,
              right: 16,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                offset: _selectedMapId == null
                    ? const Offset(0, -0.08)
                    : Offset.zero,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: _selectedMapId == null ? 0 : 1,
                  child: IgnorePointer(
                    ignoring: _selectedMapId == null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _selectedMapTitle ?? 'Selected Map',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildCanvasMetricChip(
                                label: 'Nodes',
                                value: '$_loadedNodeCount',
                              ),
                              _buildCanvasMetricChip(
                                label: 'Edges',
                                value: '$_loadedEdgeCount',
                              ),
                              if (_canvasStatus != null)
                                _buildCanvasMetricChip(
                                  label: 'Status',
                                  value: _canvasStatus!,
                                  isWide: true,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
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
                          style: _workspaceIconButtonStyle(),
                          icon: const Icon(Icons.menu_rounded),
                          onPressed: () => Scaffold.of(context).openDrawer(),
                        ),
                      ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(
                            alpha: _selectedMapId == null ? 0.18 : 0.26,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _selectedMapId == null
                                ? Colors.white10
                                : primaryPurple.withValues(alpha: 0.22),
                          ),
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) {
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.08),
                                  end: Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                          child: Column(
                            key: ValueKey<String>(
                              '${_selectedMapId ?? 'workspace'}-${_isDashboardOpen ? 'dashboard' : 'canvas'}',
                            ),
                            children: [
                              Text(
                                _selectedMapId == null
                                    ? 'Workspace Overview'
                                    : (_selectedMapTitle ?? 'Map Canvas'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _selectedMapId == null
                                    ? (_isDashboardOpen
                                          ? 'Browsing pinned and recent maps'
                                          : 'Notes, maps, and graph workspace')
                                    : 'Node map canvas',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.68),
                                  fontSize: 12,
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        style: _workspaceIconButtonStyle(
                          active: _selectedMapId == null && _isDashboardOpen,
                        ),
                        icon: Icon(
                          _selectedMapId == null
                              ? (_isDashboardOpen
                                    ? Icons.close_rounded
                                    : Icons.space_dashboard_rounded)
                              : Icons.dashboard_rounded,
                        ),
                        onPressed: () {
                          if (_selectedMapId == null) {
                            _toggleDashboard();
                            return;
                          }
                          _returnToWorkspace();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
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
                      style: _workspaceIconButtonStyle(
                        active: _isDashboardOpen,
                      ),
                      icon: Icon(
                        Icons.view_agenda_rounded,
                        color: _isDashboardOpen ? primaryPurple : textGrey,
                      ),
                      onPressed: _toggleDashboard,
                      tooltip: 'Toggle Dashboard',
                    ),
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(24),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        splashColor: darkCanvas.withValues(alpha: 0.08),
                        highlightColor: darkCanvas.withValues(alpha: 0.06),
                        onTap: () {
                          _openNewNote();
                        },
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          scale: _isDashboardOpen ? 0.97 : 1,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: primaryPurple,
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryPurple.withValues(alpha: 0.18),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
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
                      ),
                    ),
                    IconButton(
                      style: _workspaceIconButtonStyle(),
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
                            Row(
                              children: [
                                const Text(
                                  'Pinned Maps',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: Colors.white10),
                                  ),
                                  child: Text(
                                    '${pinnedMaps.length}',
                                    style: TextStyle(
                                      color: textGrey.withValues(alpha: 0.88),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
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
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                        ),
                                        splashColor: primaryPurple.withValues(
                                          alpha: 0.08,
                                        ),
                                        hoverColor: primaryPurple.withValues(
                                          alpha: 0.04,
                                        ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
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
                                        trailing: _buildMapActionsButton(
                                          map,
                                          primaryPurple: primaryPurple,
                                          textGrey: textGrey,
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                const Text(
                                  'Recent Maps',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  recentMaps.isEmpty
                                      ? 'No unpinned maps'
                                      : '${recentMaps.length} available',
                                  style: TextStyle(
                                    color: textGrey.withValues(alpha: 0.72),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 128,
                              child: ListView.builder(
                                scrollDirection: Axis.horizontal,
                                itemCount: recentMaps.length,
                                itemBuilder: (context, index) {
                                  final map = recentMaps[index];
                                  return SizedBox(
                                    width: 176,
                                    child: Card(
                                      margin: EdgeInsets.only(
                                        right: index == recentMaps.length - 1
                                            ? 0
                                            : 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      color: Colors.white.withValues(
                                        alpha: 0.04,
                                      ),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(18),
                                        splashColor: primaryPurple.withValues(
                                          alpha: 0.08,
                                        ),
                                        highlightColor: primaryPurple
                                            .withValues(alpha: 0.04),
                                        onTap: () => _openMap(map),
                                        child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            12,
                                            8,
                                            12,
                                            8,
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
                                                  _buildMapActionsButton(
                                                    map,
                                                    primaryPurple:
                                                        primaryPurple,
                                                    textGrey: textGrey,
                                                  ),
                                                ],
                                              ),
                                              const Spacer(),
                                              Text(
                                                map.title,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.22,
                                                ),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                _relativeTime(map.updatedAt),
                                                style: TextStyle(
                                                  color: textGrey.withValues(
                                                    alpha: 0.62,
                                                  ),
                                                  fontSize: 12,
                                                  height: 1.2,
                                                ),
                                                maxLines: 1,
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

  Widget _buildCanvasMetricChip({
    required String label,
    required String value,
    bool isWide = false,
  }) {
    return Container(
      constraints: isWide ? const BoxConstraints(minWidth: 180) : null,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white10),
      ),
      child: RichText(
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(
                color: Color(0xFFC0BFBD),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  ButtonStyle _workspaceIconButtonStyle({bool active = false}) {
    return IconButton.styleFrom(
      backgroundColor: active
          ? const Color(0xFFC8BCF6).withValues(alpha: 0.16)
          : Colors.black.withValues(alpha: 0.22),
      foregroundColor: active ? const Color(0xFFC8BCF6) : Colors.white,
      highlightColor: const Color(0xFFC8BCF6).withValues(alpha: 0.16),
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
