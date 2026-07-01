import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme_tokens.dart';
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
import 'package:nexus/features/settings/presentation/settings_screen.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';
import 'package:nexus/shared/widgets/nexus_icon.dart';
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
  static const double _mainBottomPanelReserve = 56;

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
  late Stream<List<NoteModel>> _notesStream;
  Map<String, Offset> _mainGraphPositions = const {};
  String? _mainGraphFitSignature;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mapsFuture = _mapsRepository.fetchMaps();
    _profileFuture = _profileRepository.loadCurrentProfile();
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

  Future<void> _openSettings() async {
    await Navigator.push(context, _buildWorkspaceRoute(const SettingsScreen()));
    if (!mounted) return;
    setState(() {
      _profileFuture = _profileRepository.loadCurrentProfile();
    });
  }

  Future<void> _closeDrawerThen(Future<void> Function() action) async {
    Navigator.pop(context);
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    await action();
  }

  Widget _buildWorkspaceDrawer() {
    final tokens = AppThemeTokens.dark;
    final drawerWidth = math.min(
      380.0,
      math.max(324.0, MediaQuery.sizeOf(context).width * 0.86),
    );

    return Drawer(
      width: drawerWidth,
      semanticLabel: 'Workspace and account drawer',
      backgroundColor: tokens.canvas,
      surfaceTintColor: Colors.transparent,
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
                    _buildDrawerBrandHeader(tokens),
                    const SizedBox(height: 30),
                    _buildDrawerPrimaryAction(
                      tokens: tokens,
                      icon: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: tokens.source.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: NexusIcon(
                            NexusIcons.addPlus,
                            color: tokens.source,
                            size: 18,
                            semanticLabel: 'New note',
                          ),
                        ),
                      ),
                      label: 'New Note',
                      isAccent: true,
                      onTap: () => _closeDrawerThen(_openNewNote),
                    ),
                    const SizedBox(height: 8),
                    _buildDrawerPrimaryAction(
                      tokens: tokens,
                      icon: NexusIcon(
                        NexusIcons.notebook,
                        color: tokens.textSecondary,
                        size: 21,
                        semanticLabel: 'Notes',
                      ),
                      label: 'Notes',
                      onTap: () => _closeDrawerThen(_openNotesWorkspace),
                    ),
                    const SizedBox(height: 30),
                    _buildDrawerSectionLabel(tokens, 'Pinned Maps'),
                    const SizedBox(height: 10),
                    _buildDrawerPinnedMaps(tokens),
                    const SizedBox(height: 26),
                    _buildDrawerSectionLabel(tokens, 'Recent Maps'),
                    const SizedBox(height: 10),
                    _buildDrawerRecentMaps(tokens),
                  ],
                ),
              ),
            ),
            FutureBuilder<ProfileModel?>(
              future: _profileFuture,
              builder: (context, snapshot) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                  child: _buildDrawerAccountBar(
                    tokens: tokens,
                    profile: snapshot.data,
                    isLoading:
                        snapshot.connectionState == ConnectionState.waiting,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerBrandHeader(AppThemeTokens tokens) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: tokens.brandSoft.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tokens.brand.withValues(alpha: 0.22)),
          ),
          child: Icon(
            Icons.account_tree_rounded,
            color: tokens.brand,
            size: 24,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NEXUS',
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  height: 1,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Visual study workspace',
                style: TextStyle(
                  color: tokens.textMuted,
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDrawerPrimaryAction({
    required AppThemeTokens tokens,
    required Widget icon,
    required String label,
    required VoidCallback onTap,
    bool isAccent = false,
  }) {
    final tone = isAccent ? tokens.source : tokens.textSecondary;
    final labelColor = isAccent
        ? tokens.source.withValues(alpha: 0.92)
        : tokens.textSecondary.withValues(alpha: 0.88);

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          splashColor: tone.withValues(alpha: 0.1),
          highlightColor: tone.withValues(alpha: 0.06),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Row(
              children: [
                SizedBox(width: 32, height: 32, child: Center(child: icon)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: labelColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerSectionLabel(AppThemeTokens tokens, String label) {
    return Text(
      label,
      style: TextStyle(
        color: tokens.textMuted.withValues(alpha: 0.78),
        fontSize: 12,
        fontWeight: FontWeight.w800,
        height: 1.2,
        letterSpacing: 0.4,
      ),
    );
  }

  Widget _buildDrawerPinnedMaps(AppThemeTokens tokens) {
    return FutureBuilder<List<MapModel>>(
      future: _mapsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildDrawerQuietLine(tokens, 'Loading pinned maps...');
        }
        if (snapshot.hasError) {
          return _buildDrawerQuietLine(tokens, 'Could not load pinned maps.');
        }

        final pinnedMaps = (snapshot.data ?? const <MapModel>[])
            .where((map) => map.isPinned)
            .toList();
        if (pinnedMaps.isEmpty) {
          return _buildDrawerQuietLine(tokens, 'No pinned maps');
        }

        return Column(
          children: [
            for (final map in pinnedMaps.take(6))
              _buildDrawerMapRow(tokens: tokens, map: map, isPinned: true),
          ],
        );
      },
    );
  }

  Widget _buildDrawerRecentMaps(AppThemeTokens tokens) {
    return FutureBuilder<List<MapModel>>(
      future: _mapsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildDrawerQuietLine(tokens, 'Loading recent maps...');
        }
        if (snapshot.hasError) {
          return _buildDrawerQuietLine(tokens, 'Could not load recent maps.');
        }

        final recentMaps = (snapshot.data ?? const <MapModel>[])
            .where((map) => !map.isPinned)
            .toList();
        if (recentMaps.isEmpty) {
          return _buildDrawerQuietLine(tokens, 'No recent maps');
        }

        return Column(
          children: [
            for (final map in recentMaps.take(5))
              _buildDrawerMapRow(tokens: tokens, map: map, isPinned: false),
          ],
        );
      },
    );
  }

  Widget _buildDrawerQuietLine(AppThemeTokens tokens, String message) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Text(
        message,
        style: TextStyle(
          color: tokens.textMuted.withValues(alpha: 0.72),
          fontSize: 13,
          height: 1.35,
          letterSpacing: 0,
        ),
      ),
    );
  }

  Widget _buildDrawerMapRow({
    required AppThemeTokens tokens,
    required MapModel map,
    required bool isPinned,
  }) {
    final title = map.title.trim().isEmpty ? 'Generated Node Map' : map.title;
    final timeLabel = _relativeTime(map.updatedAt);

    return Semantics(
      button: true,
      label: 'Open ${isPinned ? 'pinned' : 'recent'} map $title',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          splashColor: tokens.brandAccent.withValues(alpha: 0.09),
          highlightColor: tokens.brandAccent.withValues(alpha: 0.05),
          onTap: () => _closeDrawerThen(() => _openMap(map)),
          onLongPress: () {
            HapticFeedback.mediumImpact();
            _confirmDeleteMap(map);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: Center(
                    child: Icon(
                      Icons.account_tree_rounded,
                      color: isPinned
                          ? tokens.brandAccent
                          : tokens.textSecondary.withValues(alpha: 0.7),
                      size: 21,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textPrimary.withValues(alpha: 0.9),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        timeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textMuted.withValues(alpha: 0.72),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          height: 1.2,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: isPinned ? 'Unpin map' : 'Pin map',
                  child: IconButton(
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    tooltip: isPinned ? 'Unpin map' : 'Pin map',
                    onPressed: () => _togglePin(map),
                    icon: NexusIcon(
                      NexusIcons.star,
                      color: isPinned
                          ? tokens.source
                          : tokens.textMuted.withValues(alpha: 0.55),
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerAccountBar({
    required AppThemeTokens tokens,
    required ProfileModel? profile,
    required bool isLoading,
  }) {
    final avatarUrl = profile?.avatarUrl?.trim();
    final hasRemoteImage =
        avatarUrl != null &&
        avatarUrl.isNotEmpty &&
        (avatarUrl.startsWith('http://') || avatarUrl.startsWith('https://'));
    final fallbackEmail = Supabase.instance.client.auth.currentUser?.email
        ?.trim();
    final displayName =
        profile?.effectiveDisplayName ?? fallbackEmail ?? 'Nexus User';

    return Semantics(
      button: true,
      label: 'Open account and settings',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            Navigator.pop(context);
            await Future<void>.delayed(const Duration(milliseconds: 70));
            if (!mounted) return;
            await _openSettings();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: tokens.surfaceStrong,
                  backgroundImage: hasRemoteImage
                      ? NetworkImage(avatarUrl)
                      : null,
                  child: hasRemoteImage
                      ? null
                      : isLoading
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.brandAccent,
                          ),
                        )
                      : Text(
                          profile?.initials ?? _fallbackInitial(displayName),
                          style: TextStyle(
                            color: tokens.textPrimary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  Icons.settings_outlined,
                  color: tokens.textSecondary,
                  size: 23,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _fallbackInitial(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return 'N';
    return trimmed.substring(0, 1).toUpperCase();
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: darkCanvas,
        drawer: _buildWorkspaceDrawer(),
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
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 24;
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
            padding: EdgeInsets.fromLTRB(24, 16, 24, bottomPadding),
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
