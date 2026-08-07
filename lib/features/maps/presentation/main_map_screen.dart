import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/archive/presentation/archive_screen.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';
import 'package:nexus/features/maps/presentation/main_graph_hint_store.dart';
import 'package:nexus/features/maps/presentation/generated_map_screen.dart';
import 'package:nexus/features/maps/presentation/main_graph_layout_store.dart';
import 'package:nexus/features/maps/presentation/main_graph_screen.dart';
import 'package:nexus/features/maps/presentation/map_canvas_data.dart';
import 'package:nexus/features/maps/presentation/note_detail_graph_screen.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/notes/presentation/note_editor_screen.dart';
import 'package:nexus/features/notes/presentation/notes_directory_screen.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
import 'package:nexus/features/settings/presentation/settings_screen.dart';
import 'package:nexus/features/tags/data/tag_model.dart';
import 'package:nexus/features/tags/data/tags_repository.dart';
import 'package:nexus/features/tags/presentation/tag_management_screen.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/archive_undo_notice.dart';
import 'package:nexus/shared/widgets/loading_view.dart';
import 'package:nexus/shared/widgets/nexus_icon.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MainMapScreen extends StatefulWidget {
  const MainMapScreen({super.key});

  @override
  State<MainMapScreen> createState() => _MainMapScreenState();
}

class _MapActionSheet extends StatelessWidget {
  const _MapActionSheet({
    required this.map,
    required this.onTogglePin,
    required this.onRename,
    required this.onArchive,
  });

  final MapModel map;
  final Future<void> Function() onTogglePin;
  final Future<void> Function() onRename;
  final Future<void> Function() onArchive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final title = map.title.trim().isEmpty
        ? 'Generated Node Map'
        : map.title.trim();
    return Container(
      width: 264,
      decoration: BoxDecoration(
        color: tokens.surfaceStrong,
        borderRadius: BorderRadius.circular(NexusRadius.lg),
        border: Border.all(color: tokens.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(NexusSpacing.xs),
        child: Semantics(
          label: 'Actions for $title',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MapActionTile(
                icon: map.isPinned
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
                label: map.isPinned ? 'Unpin' : 'Pin',
                onTap: onTogglePin,
              ),
              _MapActionTile(
                icon: Icons.edit_outlined,
                label: 'Rename',
                onTap: onRename,
              ),
              _MapActionTile(
                icon: Icons.archive_outlined,
                label: 'Archive',
                onTap: onArchive,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapActionTile extends StatelessWidget {
  const _MapActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(NexusRadius.md),
        onTap: () => unawaited(onTap()),
        child: Semantics(
          button: true,
          label: label,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: NexusSpacing.minTouchTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: NexusSpacing.sm),
              child: Row(
                children: [
                  Icon(icon, color: tokens.textSecondary, size: 20),
                  const SizedBox(width: NexusSpacing.sm),
                  Text(
                    label,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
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
  static const double _mainCanvasSafeInset = 220;

  final _mapsRepository = const MapsRepository();
  final _profileRepository = const ProfileRepository();
  final _tagsRepository = const TagsRepository();
  final _mainGraphLayoutStore = const MainGraphLayoutStore();
  final _mainGraphHintStore = const MainGraphHintStore();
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
  String? _selectedMainGraphNodeId;
  Timer? _persistDebounce;
  Timer? _mainGraphLayoutPersistDebounce;
  StreamSubscription<AuthState>? _authSubscription;

  late Future<List<MapModel>> _mapsFuture;
  late Future<ProfileModel?> _profileFuture;
  late Future<List<TagModel>> _tagsFuture;
  late Future<List<NoteTagLinkModel>> _noteTagLinksFuture;
  late Stream<List<NoteModel>> _notesStream;
  Map<String, Offset> _mainGraphPositions = const {};
  String? _mainGraphFitSignature;
  bool _mainGraphLayoutRestored = false;
  bool _mainGraphLayoutLoaded = false;
  Set<String> _activeGraphTagFilterIds = const <String>{};
  Map<String, String> _activeGraphTagFilterNamesById = const <String, String>{};
  MainGraphTagFilterMode _activeGraphTagFilterMode = MainGraphTagFilterMode.any;
  bool _mainGraphOneNoteHintDismissed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _mapsFuture = _mapsRepository.fetchMaps();
    _profileFuture = _profileRepository.loadCurrentProfile();
    _tagsFuture = _buildTagsFuture();
    _noteTagLinksFuture = _buildNoteTagLinksFuture();
    _notesStream = _buildNotesStream();
    _transformController.value = Matrix4.identity();
    _transformController.addListener(_onTransformChanged);
    unawaited(_restoreMainGraphLayout());
    unawaited(_loadMainGraphHintState());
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
    _mainGraphLayoutPersistDebounce?.cancel();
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
      _tagsFuture = _buildTagsFuture();
      _noteTagLinksFuture = _buildNoteTagLinksFuture();
      _notesStream = _buildNotesStream();
    });
    unawaited(_reconcileActiveGraphTagFilters());
    unawaited(_loadMainGraphHintState());
  }

  Future<void> _loadMainGraphHintState() async {
    final dismissed = await _mainGraphHintStore.isOneNoteHintDismissed();
    if (!mounted || dismissed == _mainGraphOneNoteHintDismissed) return;
    setState(() {
      _mainGraphOneNoteHintDismissed = dismissed;
    });
  }

  void _dismissMainGraphOneNoteHint() {
    if (!_mainGraphOneNoteHintDismissed) {
      setState(() {
        _mainGraphOneNoteHintDismissed = true;
      });
    }
    unawaited(_mainGraphHintStore.setOneNoteHintDismissed(true));
  }

  void _resetMainGraphEmptyViewport() {
    if (_selectedMapId != null) return;

    final identity = Matrix4.identity();
    if (_matrixStorageEquals(_transformController.value, identity) &&
        (_currentScale - 1.0).abs() < 0.01) {
      return;
    }

    _transformController.value = identity;
    if (!mounted) return;
    setState(() {
      _currentScale = 1.0;
    });
  }

  bool _matrixStorageEquals(Matrix4 first, Matrix4 second) {
    final a = first.storage;
    final b = second.storage;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 0.0001) {
        return false;
      }
    }
    return true;
  }

  Future<void> _reconcileActiveGraphTagFilters() async {
    if (_activeGraphTagFilterIds.isEmpty) {
      return;
    }

    try {
      final tags = await _tagsRepository.fetchTags();
      if (!mounted) return;

      final tagsById = {for (final tag in tags) tag.id: tag};
      final nextIds = _activeGraphTagFilterIds
          .where(tagsById.containsKey)
          .toSet();
      final nextNames = {
        for (final tagId in nextIds) tagId: tagsById[tagId]!.name,
      };
      final removedSelectedTag =
          _selectedMainGraphNodeId != null &&
          _selectedMainGraphNodeId!.startsWith('tag:') &&
          !nextIds.contains(_selectedMainGraphNodeId!.substring(4));
      final idsChanged =
          nextIds.length != _activeGraphTagFilterIds.length ||
          !nextIds.containsAll(_activeGraphTagFilterIds);
      final namesChanged = nextNames.entries.any(
        (entry) => _activeGraphTagFilterNamesById[entry.key] != entry.value,
      );

      if (!idsChanged && !namesChanged && !removedSelectedTag) {
        return;
      }

      setState(() {
        _activeGraphTagFilterIds = nextIds;
        _activeGraphTagFilterNamesById = nextNames;
        if (removedSelectedTag) {
          _selectedMainGraphNodeId = null;
        }
      });
    } catch (_) {
      // Filter reconciliation is best-effort UI cleanup after tag mutations.
    }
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

  Future<void> _openArchiveWorkspace() async {
    await Navigator.push(context, _buildWorkspaceRoute(const ArchiveScreen()));
    if (!mounted) return;
    _reloadMaps();
  }

  Future<void> _openTagsWorkspace() async {
    await Navigator.push(
      context,
      _buildWorkspaceRoute(const TagManagementScreen()),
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
      _noteTagLinksFuture = _buildNoteTagLinksFuture();
      _tagsFuture = _buildTagsFuture();
      _notesStream = _buildNotesStream();
      _selectedMapId = null;
      _selectedMapTitle = null;
      _selectedMainGraphNodeId = null;
      _mainGraphFitSignature = null;
      _mapCanvasFuture = null;
      _loadedNodeCount = 0;
      _loadedEdgeCount = 0;
      _canvasStatus = null;
      _isDashboardOpen = openDashboard;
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
    final tokens = context.nexusTokens;
    final drawerWidth = math.min(
      380.0,
      math.max(324.0, MediaQuery.sizeOf(context).width * 0.86),
    );

    return Drawer(
      width: drawerWidth,
      semanticLabel: 'Workspace and account drawer',
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? tokens.surface
          : tokens.surfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(28)),
        side: BorderSide(color: tokens.border),
      ),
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
                    const SizedBox(height: 8),
                    _buildDrawerPrimaryAction(
                      tokens: tokens,
                      icon: Icon(
                        Icons.inventory_2_outlined,
                        color: tokens.textSecondary,
                        size: 21,
                        semanticLabel: 'Archive',
                      ),
                      label: 'Archive',
                      onTap: () => _closeDrawerThen(_openArchiveWorkspace),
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
                'PALADIA',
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
    Offset? pressPosition;

    return Semantics(
      button: true,
      label: 'Open ${isPinned ? 'pinned' : 'recent'} map $title',
      child: Listener(
        onPointerDown: (event) => pressPosition = event.position,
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
              _showMapActions(map, anchor: pressPosition);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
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
                  ],
                ),
              ),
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
        profile?.effectiveDisplayName ?? fallbackEmail ?? 'Paladia User';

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
                      ? NexusMorphLoader(
                          size: NexusLoaderSize.sm,
                          color: tokens.brandAccent,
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

  Future<List<TagModel>> _buildTagsFuture() {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return Future<List<TagModel>>.value(const <TagModel>[]);
    }
    return _tagsRepository.fetchTags();
  }

  Future<List<NoteTagLinkModel>> _buildNoteTagLinksFuture() {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return Future<List<NoteTagLinkModel>>.value(const <NoteTagLinkModel>[]);
    }
    return _tagsRepository.fetchNoteTagLinks();
  }

  Future<Set<String>> _fetchActiveNoteIds() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return const <String>{};

    final rows = await Supabase.instance.client
        .from('notes')
        .select('id')
        .eq('owner_id', user.id)
        .isFilter('archived_at', null);

    return (rows as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map((row) => row['id'] as String?)
        .whereType<String>()
        .toSet();
  }

  Future<_GraphTagFilterSheetData> _buildGraphTagFilterSheetData() async {
    final results = await Future.wait<Object>([
      _buildTagsFuture(),
      _buildNoteTagLinksFuture(),
      _fetchActiveNoteIds(),
    ]);
    final tags = results[0] as List<TagModel>;
    final noteTagLinks = results[1] as List<NoteTagLinkModel>;
    final activeNoteIds = results[2] as Set<String>;
    final tagIds = tags.map((tag) => tag.id).toSet();
    final noteCountsByTagId = <String, int>{};
    for (final link in noteTagLinks) {
      if (!tagIds.contains(link.tagId) ||
          !activeNoteIds.contains(link.noteId)) {
        continue;
      }
      noteCountsByTagId.update(
        link.tagId,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    return _GraphTagFilterSheetData(
      tags: tags,
      noteCountsByTagId: noteCountsByTagId,
    );
  }

  bool get _hasActiveGraphTagFilters => _activeGraphTagFilterIds.isNotEmpty;

  String get _activeGraphTagFilterSummary {
    if (_activeGraphTagFilterIds.isEmpty) return '';
    final count = _activeGraphTagFilterIds.length;
    return '$count tag${count == 1 ? '' : 's'} active';
  }

  String get _activeGraphTagFilterDetail {
    if (_activeGraphTagFilterIds.isEmpty) {
      return 'Choose tags to dim unrelated notes.';
    }

    final names = _activeGraphTagFilterIds
        .map((tagId) => _activeGraphTagFilterNamesById[tagId])
        .whereType<String>()
        .toList(growable: false);
    if (names.isEmpty) {
      return _activeGraphTagFilterMode == MainGraphTagFilterMode.all
          ? 'Showing notes matching all selected tags.'
          : 'Showing notes matching any selected tag.';
    }
    final modeText = _activeGraphTagFilterMode == MainGraphTagFilterMode.all
        ? 'All selected'
        : 'Any selected';
    return '$modeText: ${names.join(', ')}';
  }

  void _toggleGraphTagFilter(TagModel tag) {
    final nextIds = Set<String>.from(_activeGraphTagFilterIds);
    final nextNames = Map<String, String>.from(_activeGraphTagFilterNamesById);
    if (nextIds.contains(tag.id)) {
      nextIds.remove(tag.id);
      nextNames.remove(tag.id);
    } else {
      nextIds.add(tag.id);
      nextNames[tag.id] = tag.name;
    }

    setState(() {
      _activeGraphTagFilterIds = nextIds;
      _activeGraphTagFilterNamesById = nextNames;
      _selectedMainGraphNodeId = null;
    });
  }

  void _clearGraphTagFilters() {
    setState(() {
      _activeGraphTagFilterIds = const <String>{};
      _activeGraphTagFilterNamesById = const <String, String>{};
      _selectedMainGraphNodeId = null;
    });
  }

  void _setGraphTagFilterMode(MainGraphTagFilterMode mode) {
    if (_activeGraphTagFilterMode == mode) return;
    setState(() {
      _activeGraphTagFilterMode = mode;
      _selectedMainGraphNodeId = null;
    });
  }

  Future<void> _openGraphTagFilterSheet() async {
    final filterDataFuture = _buildGraphTagFilterSheetData();
    setState(() {
      _noteTagLinksFuture = _buildNoteTagLinksFuture();
    });

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return _buildGraphTagFilterSheet(
              filterDataFuture,
              refreshSheet: setSheetState,
            );
          },
        );
      },
    );
  }

  Widget _buildGraphTagFilterSheet(
    Future<_GraphTagFilterSheetData> filterDataFuture, {
    required StateSetter refreshSheet,
  }) {
    final tokens = context.nexusTokens;
    final accent = tokens.source;
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 14;

    return SafeArea(
      top: false,
      child: DraggableScrollableSheet(
        initialChildSize: 0.46,
        minChildSize: 0.32,
        maxChildSize: 0.82,
        expand: false,
        builder: (context, scrollController) {
          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                color: tokens.surfaceRaised.withValues(alpha: 0.96),
                padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
                child: FutureBuilder<_GraphTagFilterSheetData>(
                  future: filterDataFuture,
                  builder: (context, snapshot) {
                    final data = snapshot.data;
                    final tags = data?.tags ?? const <TagModel>[];
                    final hasStatusBody =
                        snapshot.connectionState == ConnectionState.waiting ||
                        snapshot.hasError ||
                        tags.isEmpty;

                    return CustomScrollView(
                      controller: scrollController,
                      slivers: [
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  width: 42,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: tokens.borderStrong.withValues(
                                      alpha: 0.6,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: accent.withValues(alpha: 0.18),
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.filter_alt_outlined,
                                      color: accent,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      'Graph Filter',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: tokens.textPrimary,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  _buildClearGraphFiltersButton(refreshSheet),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _activeGraphTagFilterDetail,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.textSecondary.withValues(
                                    alpha: 0.82,
                                  ),
                                  fontSize: 13,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 14),
                              _buildGraphFilterModeControl(refreshSheet),
                              const SizedBox(height: 18),
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting)
                                LoadingView(
                                  message: 'Loading tags...',
                                  textStyle: TextStyle(
                                    color: tokens.textSecondary,
                                  ),
                                  indicatorColor: tokens.source,
                                )
                              else if (snapshot.hasError)
                                ErrorView(
                                  message: 'Failed to load tags.',
                                  messageStyle: TextStyle(
                                    color: tokens.textSecondary,
                                  ),
                                  onRetry: () {
                                    Navigator.pop(context);
                                    _openGraphTagFilterSheet();
                                  },
                                )
                              else if (tags.isEmpty)
                                EmptyState(
                                  message: 'No tags saved yet.',
                                  icon: Icons.sell_outlined,
                                  textStyle: TextStyle(
                                    color: tokens.textSecondary,
                                    fontSize: 16,
                                  ),
                                  iconColor: tokens.textMuted,
                                ),
                              if (hasStatusBody) const SizedBox(height: 18),
                            ],
                          ),
                        ),
                        if (snapshot.hasData && tags.isNotEmpty)
                          SliverList.separated(
                            itemCount: tags.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final tag = tags[index];
                              return _buildGraphTagFilterRow(
                                tag: tag,
                                noteCount: data?.noteCountsByTagId[tag.id] ?? 0,
                                isSelected: _activeGraphTagFilterIds.contains(
                                  tag.id,
                                ),
                                refreshSheet: refreshSheet,
                              );
                            },
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 8)),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildGraphTagFilterRow({
    required TagModel tag,
    required int noteCount,
    required bool isSelected,
    required StateSetter refreshSheet,
  }) {
    final tokens = context.nexusTokens;
    final accent = tokens.source;

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Filter graph by tag ${tag.name}',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          splashColor: accent.withValues(alpha: 0.1),
          highlightColor: accent.withValues(alpha: 0.06),
          onTap: () {
            _toggleGraphTagFilter(tag);
            refreshSheet(() {});
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isSelected
                  ? accent.withValues(alpha: 0.14)
                  : tokens.surface.withValues(alpha: 0.62),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected
                    ? accent.withValues(alpha: 0.34)
                    : tokens.border.withValues(alpha: 0.72),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isSelected ? Icons.check_circle_rounded : Icons.sell_outlined,
                  color: isSelected
                      ? accent
                      : tokens.textSecondary.withValues(alpha: 0.78),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tag.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isSelected
                          ? tokens.textPrimary
                          : tokens.textSecondary,
                      fontSize: 15,
                      fontWeight: isSelected
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '$noteCount',
                  style: TextStyle(
                    color: isSelected
                        ? accent
                        : tokens.textSecondary.withValues(alpha: 0.68),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGraphFilterModeControl(StateSetter refreshSheet) {
    final tokens = context.nexusTokens;
    final filterAccent = tokens.source;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.canvas.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.border.withValues(alpha: 0.68)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildGraphFilterModeOption(
              label: 'Any',
              semanticsLabel: 'Match any selected tag',
              mode: MainGraphTagFilterMode.any,
              accent: filterAccent,
              refreshSheet: refreshSheet,
            ),
          ),
          Expanded(
            child: _buildGraphFilterModeOption(
              label: 'All',
              semanticsLabel: 'Match all selected tags',
              mode: MainGraphTagFilterMode.all,
              accent: filterAccent,
              refreshSheet: refreshSheet,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGraphFilterModeOption({
    required String label,
    required String semanticsLabel,
    required MainGraphTagFilterMode mode,
    required Color accent,
    required StateSetter refreshSheet,
  }) {
    final tokens = context.nexusTokens;
    final selected = _activeGraphTagFilterMode == mode;

    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          splashColor: accent.withValues(alpha: 0.12),
          highlightColor: accent.withValues(alpha: 0.08),
          onTap: () {
            _setGraphTagFilterMode(mode);
            refreshSheet(() {});
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: selected
                  ? accent.withValues(alpha: 0.18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? accent.withValues(alpha: 0.34)
                    : Colors.transparent,
              ),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? tokens.textPrimary : tokens.textSecondary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildClearGraphFiltersButton(StateSetter refreshSheet) {
    final tokens = context.nexusTokens;
    final accent = tokens.source;
    final enabled = _hasActiveGraphTagFilters;

    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Clear all graph tag filters',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          splashColor: accent.withValues(alpha: 0.12),
          highlightColor: accent.withValues(alpha: 0.06),
          onTap: enabled
              ? () {
                  _clearGraphTagFilters();
                  refreshSheet(() {});
                }
              : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: enabled
                  ? accent.withValues(alpha: 0.12)
                  : tokens.surface.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: enabled
                    ? accent.withValues(alpha: 0.24)
                    : tokens.border.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.close_rounded,
                  color: enabled ? accent : tokens.textMuted,
                  size: 16,
                ),
                const SizedBox(width: 5),
                Text(
                  'Clear all',
                  style: TextStyle(
                    color: enabled ? accent : tokens.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onTransformChanged() {
    final nextScale = _transformController.value.getMaxScaleOnAxis();
    _scheduleMainGraphLayoutPersist();
    if ((nextScale - _currentScale).abs() < 0.02) return;
    if (!mounted) return;
    setState(() {
      _currentScale = nextScale;
    });
  }

  Future<void> _restoreMainGraphLayout() async {
    final snapshot = await _mainGraphLayoutStore.load();
    if (!mounted) return;

    setState(() {
      if (snapshot != null) {
        final normalized = _insetMainGraphPositions(snapshot.positions);
        final shifted =
            normalized.length == snapshot.positions.length &&
            normalized.entries.any(
              (entry) => snapshot.positions[entry.key] != entry.value,
            );
        _mainGraphPositions = normalized;
        _mainGraphLayoutRestored = normalized.isNotEmpty && !shifted;
        final transform = snapshot.transform;
        if (transform != null && !shifted) {
          _transformController.value = Matrix4.fromList(transform);
          _currentScale = _transformController.value.getMaxScaleOnAxis();
        }
      }
      _mainGraphLayoutLoaded = true;
    });
  }

  void _scheduleMainGraphLayoutPersist() {
    if (!_mainGraphLayoutLoaded ||
        _selectedMapId != null ||
        _mainGraphPositions.isEmpty) {
      return;
    }
    _mainGraphLayoutPersistDebounce?.cancel();
    _mainGraphLayoutPersistDebounce = Timer(
      const Duration(milliseconds: 320),
      () {
        final snapshot = MainGraphLayoutSnapshot(
          positions: Map<String, Offset>.from(_mainGraphPositions),
          transform: List<double>.from(_transformController.value.storage),
        );
        unawaited(_mainGraphLayoutStore.save(snapshot));
      },
    );
  }

  Map<String, Offset> _buildMainGraphPositions(
    List<MainGraphNodeData> graphNodes,
  ) {
    if (graphNodes.isEmpty) return const {};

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
    final tagNodes = graphNodes
        .where((node) => node.kind == MainGraphNodeKind.tag)
        .toList(growable: false);
    final noteNodes = graphNodes
        .where((node) => node.kind == MainGraphNodeKind.note)
        .toList(growable: false);
    final positions = <String, Offset>{};

    for (var i = 0; i < tagNodes.length; i++) {
      final tagNode = tagNodes[i];
      final angle = tagNodes.length == 1
          ? 0.0
          : (i / tagNodes.length) * math.pi * 2;
      final radius = tagNodes.length == 1 ? 0.0 : 72.0;
      positions[tagNode.id] = _clampMainGraphPosition(
        Offset(
          center.dx + (radius * math.cos(angle)),
          center.dy + (radius * math.sin(angle)),
        ),
      );
    }

    for (var i = 0; i < noteNodes.length; i++) {
      final noteNode = noteNodes[i];
      final t = i / math.max(1, noteNodes.length - 1);
      final angle = (i * 2.3999632297);
      final minNoteRadius = tagNodes.isEmpty ? 126.0 : 238.0;
      final radius =
          minNoteRadius +
          (math.max(0.0, maxRadius - minNoteRadius) * math.sqrt(t));
      positions[noteNode.id] = _clampMainGraphPosition(
        Offset(
          center.dx + (radius * math.cos(angle)),
          center.dy + (radius * math.sin(angle)),
        ),
      );
    }

    return positions;
  }

  Map<String, Offset> _syncMainGraphPositions(
    List<MainGraphNodeData> graphNodes,
  ) {
    final seeded = _buildMainGraphPositions(graphNodes);
    final signature = _mainGraphSignature(graphNodes);
    if (_mainGraphPositions.isEmpty) {
      _mainGraphPositions = seeded;
      _scheduleMainGraphFit(signature, _mainGraphPositions);
      return _mainGraphPositions;
    }

    final next = <String, Offset>{};
    next.addAll(_mainGraphPositions);
    for (final node in graphNodes) {
      next[node.id] = _mainGraphPositions[node.id] ?? seeded[node.id]!;
    }
    if (_selectedMainGraphNodeId != null &&
        !graphNodes.any((node) => node.id == _selectedMainGraphNodeId)) {
      _selectedMainGraphNodeId = null;
    }
    _mainGraphPositions = next;
    if (!_mainGraphLayoutRestored) {
      _scheduleMainGraphFit(signature, _mainGraphPositions);
    }
    return _mainGraphPositions;
  }

  String _mainGraphSignature(List<MainGraphNodeData> graphNodes) {
    final ids = graphNodes.map((node) => node.id).toList()..sort();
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
      position.dx.clamp(
        _mainCanvasSafeInset,
        _canvasSize - _mainFitNodeWidth - _mainCanvasSafeInset,
      ),
      position.dy.clamp(
        _mainCanvasSafeInset,
        _canvasSize - _mainFitNodeHeight - _mainCanvasSafeInset,
      ),
    );
  }

  Map<String, Offset> _insetMainGraphPositions(Map<String, Offset> positions) {
    if (positions.isEmpty) return positions;

    final bounds = _mainGraphPositionBounds(positions);
    final dx = math.max(0.0, _mainCanvasSafeInset - bounds.left);
    final dy = math.max(0.0, _mainCanvasSafeInset - bounds.top);
    if (dx == 0 && dy == 0) {
      return positions;
    }

    return positions.map(
      (key, value) =>
          MapEntry(key, _clampMainGraphPosition(value.translate(dx, dy))),
    );
  }

  void _focusMainNode(String noteId) {
    if (_selectedMainGraphNodeId == noteId) return;
    setState(() {
      _selectedMainGraphNodeId = noteId;
    });
  }

  void _dragMainNode(String nodeId, Offset delta) {
    final current = _mainGraphPositions[nodeId];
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
      _selectedMainGraphNodeId = nodeId;
      _mainGraphPositions = {..._mainGraphPositions, nodeId: next};
    });
    _mainGraphLayoutRestored = true;
    _scheduleMainGraphLayoutPersist();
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
    HapticFeedback.selectionClick();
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

  Future<void> _showMapActions(MapModel map, {Offset? anchor}) {
    return showDialog<void>(
      context: context,
      useSafeArea: false,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.18),
      builder: (dialogContext) => LayoutBuilder(
        builder: (context, constraints) {
          const menuWidth = 264.0;
          const menuHeight = 180.0;
          const edgeInset = 18.0;
          final padding = MediaQuery.paddingOf(context);
          final maxLeft = constraints.maxWidth - menuWidth - edgeInset;
          final anchorPosition =
              anchor ??
              Offset(maxLeft, constraints.maxHeight - menuHeight - 112);
          final left = (anchorPosition.dx - 42).clamp(edgeInset, maxLeft);
          final safeTop = padding.top + edgeInset;
          final safeBottom = constraints.maxHeight - padding.bottom - edgeInset;
          final belowAnchor = anchorPosition.dy + 14;
          final preferredTop = belowAnchor + menuHeight <= safeBottom
              ? belowAnchor
              : anchorPosition.dy - menuHeight - 14;
          final top = preferredTop.clamp(safeTop, safeBottom - menuHeight);

          return Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                width: menuWidth,
                child: _MapActionSheet(
                  map: map,
                  onTogglePin: () async {
                    Navigator.pop(dialogContext);
                    await _togglePin(map);
                  },
                  onRename: () async {
                    Navigator.pop(dialogContext);
                    await _renameMap(map);
                  },
                  onArchive: () async {
                    Navigator.pop(dialogContext);
                    await _archiveMap(map);
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _renameMap(MapModel map) async {
    final controller = TextEditingController(text: map.title.trim());
    final nextTitle = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final tokens = dialogContext.nexusTokens;
        return AlertDialog(
          backgroundColor: tokens.surfaceStrong,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(NexusRadius.lg),
            side: BorderSide(color: tokens.border),
          ),
          title: Text(
            'Rename map',
            style: TextStyle(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Map title'),
            onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text('Rename'),
            ),
          ],
        );
      },
    );
    controller.dispose();

    if (nextTitle == null ||
        nextTitle.isEmpty ||
        nextTitle == map.title.trim()) {
      return;
    }
    try {
      await _mapsRepository.renameMap(mapId: map.id, title: nextTitle);
      if (!mounted) return;
      if (_selectedMapId == map.id) {
        setState(() => _selectedMapTitle = nextTitle);
      }
      _reloadMaps();
      _showWorkspaceMessage('Map renamed.');
    } catch (_) {
      if (mounted) {
        _showWorkspaceMessage('Could not rename the map.', isError: true);
      }
    }
  }

  Future<void> _archiveMap(MapModel map) async {
    try {
      await _mapsRepository.archiveMap(map.id);
      if (!mounted) return;
      if (_selectedMapId == map.id) {
        _returnToWorkspace(openDashboard: true);
      } else {
        _reloadMaps();
      }
      showArchiveUndoNotice(
        context,
        message: 'Map moved to Archive.',
        onUndo: () async {
          try {
            await _mapsRepository.restoreMap(map.id);
            if (mounted) _reloadMaps();
          } catch (_) {
            if (mounted) {
              _showWorkspaceMessage(
                'Could not restore the map.',
                isError: true,
              );
            }
          }
        },
      );
    } catch (_) {
      if (mounted) {
        _showWorkspaceMessage('Could not archive the map.', isError: true);
      }
    }
  }

  void _showWorkspaceMessage(String message, {bool isError = false}) {
    final tokens = context.nexusTokens;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: Duration(milliseconds: isError ? 2200 : 1400),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 110),
        backgroundColor: isError ? tokens.danger : tokens.surfaceStrong,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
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
    final tokens = context.nexusTokens;
    final darkCanvas = tokens.canvas;
    final darkPanel = tokens.surfaceRaised;
    final primaryPurple = tokens.source;
    final textGrey = tokens.textSecondary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final systemUiOverlayStyle = AppTheme.systemOverlayStyleFor(
      tokens,
      Theme.of(context).brightness,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemUiOverlayStyle,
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
                decoration: BoxDecoration(
                  image: DecorationImage(
                    image: AssetImage('assets/grid_pattern.png'),
                    repeat: ImageRepeat.repeat,
                    opacity: isDark ? 0.05 : 0.1,
                    colorFilter: isDark
                        ? null
                        : ColorFilter.mode(
                            tokens.brand.withValues(alpha: 0.38),
                            BlendMode.srcIn,
                          ),
                  ),
                ),
                child: _selectedMapId == null
                    ? MainGraphScreen(
                        notesStream: _notesStream,
                        tagsFuture: _tagsFuture,
                        noteTagLinksFuture: _noteTagLinksFuture,
                        syncPositions: _syncMainGraphPositions,
                        currentScale: _currentScale,
                        nodeRadius: _nodeRadius,
                        selectedNodeId: _selectedMainGraphNodeId,
                        activeTagIds: _activeGraphTagFilterIds,
                        activeTagFilterMode: _activeGraphTagFilterMode,
                        showOneNoteHint: !_mainGraphOneNoteHintDismissed,
                        onNodeFocus: _focusMainNode,
                        onNodeDrag: _dragMainNode,
                        onNoteTap: (note) async {
                          _focusMainNode(MainGraphNodeIds.note(note.id));
                          await Navigator.push(
                            context,
                            _buildWorkspaceRoute(NoteEditorScreen(note: note)),
                          );
                          _reloadMaps();
                        },
                        onTagTap: (tag) {
                          _focusMainNode(MainGraphNodeIds.tag(tag.id));
                        },
                        onCreateNote: _openNewNote,
                        onDismissOneNoteHint: _dismissMainGraphOneNoteHint,
                        onEmptyGraphObserved: _resetMainGraphEmptyViewport,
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
                      isDark
                          ? Colors.black.withValues(alpha: 0.18)
                          : tokens.brand.withValues(alpha: 0.06),
                      Colors.transparent,
                      isDark
                          ? Colors.black.withValues(alpha: 0.08)
                          : tokens.brand.withValues(alpha: 0.025),
                      isDark
                          ? Colors.black.withValues(alpha: 0.22)
                          : tokens.brand.withValues(alpha: 0.055),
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
                        color: tokens.surfaceStrong,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: tokens.border),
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
                            style: TextStyle(
                              color: tokens.textPrimary,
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
                        padding: _selectedMapId == null
                            ? EdgeInsets.zero
                            : const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                        decoration: _selectedMapId == null
                            ? null
                            : BoxDecoration(
                                color: tokens.surfaceStrong,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: primaryPurple.withValues(alpha: 0.22),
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
                          child: _selectedMapId == null
                              ? Text(
                                  key: ValueKey<String>('graph-view-title'),
                                  'Graph View',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                )
                              : Column(
                                  key: ValueKey<String>(
                                    '${_selectedMapId ?? 'workspace'}-${_isDashboardOpen ? 'dashboard' : 'canvas'}',
                                  ),
                                  children: [
                                    Text(
                                      _selectedMapTitle ?? 'Map Canvas',
                                      style: TextStyle(
                                        color: tokens.textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Node map canvas',
                                      style: TextStyle(
                                        color: tokens.textSecondary,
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
                          active: _selectedMapId == null,
                        ),
                        icon: Icon(
                          _selectedMapId == null
                              ? Icons.sell_outlined
                              : Icons.dashboard_rounded,
                        ),
                        onPressed: () {
                          if (_selectedMapId == null) {
                            _openTagsWorkspace();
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
            if (_selectedMapId == null)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 64,
                right: 18,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: _isDashboardOpen ? 0 : 1,
                  child: IgnorePointer(
                    ignoring: _isDashboardOpen,
                    child: _buildGraphTagFilterButton(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGraphTagFilterButton() {
    final tokens = context.nexusTokens;
    final filterAccent = tokens.source;
    final hasFilter = _hasActiveGraphTagFilters;
    final summary = _activeGraphTagFilterSummary;
    final modeLabel = _activeGraphTagFilterMode == MainGraphTagFilterMode.all
        ? 'matching all selected tags'
        : 'matching any selected tag';

    return Semantics(
      button: true,
      label: hasFilter
          ? 'Graph filter active: $summary, $modeLabel'
          : 'Open graph tag filter',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          splashColor: filterAccent.withValues(alpha: 0.12),
          highlightColor: filterAccent.withValues(alpha: 0.06),
          onTap: _openGraphTagFilterSheet,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.center,
            constraints: BoxConstraints(
              minWidth: 42,
              maxWidth: hasFilter ? 190 : 42,
              minHeight: 42,
            ),
            padding: EdgeInsets.symmetric(
              horizontal: hasFilter ? 12 : 0,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              color: tokens.canvas.withValues(alpha: hasFilter ? 0.72 : 0.56),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: hasFilter
                    ? filterAccent.withValues(alpha: 0.38)
                    : tokens.border.withValues(alpha: 0.72),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 14,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  hasFilter
                      ? Icons.filter_alt_rounded
                      : Icons.filter_alt_outlined,
                  color: hasFilter ? filterAccent : tokens.textPrimary,
                  size: 19,
                ),
                if (hasFilter) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: filterAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardOverlay(
    Color darkPanel,
    Color primaryPurple,
    Color textGrey,
  ) {
    final tokens = context.nexusTokens;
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
                                  color: tokens.borderStrong,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Text(
                                  'Pinned Maps',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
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
                                    color: tokens.surfaceTint,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: tokens.border),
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
                                          style: TextStyle(
                                            color: tokens.textPrimary,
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
                                        onLongPress: () => _showMapActions(map),
                                      ),
                                    )
                                    .toList(),
                              ),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Text(
                                  'Recent Maps',
                                  style: TextStyle(
                                    color: tokens.textPrimary,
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
                                      color: tokens.surface,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(18),
                                        splashColor: primaryPurple.withValues(
                                          alpha: 0.08,
                                        ),
                                        highlightColor: primaryPurple
                                            .withValues(alpha: 0.04),
                                        onTap: () => _openMap(map),
                                        onLongPress: () => _showMapActions(map),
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
                                                ],
                                              ),
                                              const Spacer(),
                                              Text(
                                                map.title,
                                                style: TextStyle(
                                                  color: tokens.textPrimary,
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
    final tokens = context.nexusTokens;
    return Container(
      constraints: isWide ? const BoxConstraints(minWidth: 180) : null,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: tokens.surfaceTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.border),
      ),
      child: RichText(
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                color: tokens.textPrimary,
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
    final tokens = context.nexusTokens;
    return IconButton.styleFrom(
      backgroundColor: active
          ? tokens.source.withValues(alpha: 0.16)
          : tokens.surfaceRaised.withValues(alpha: 0.92),
      foregroundColor: active ? tokens.source : tokens.textPrimary,
      highlightColor: tokens.source.withValues(alpha: 0.16),
    );
  }
}

class _GraphTagFilterSheetData {
  const _GraphTagFilterSheetData({
    required this.tags,
    required this.noteCountsByTagId,
  });

  final List<TagModel> tags;
  final Map<String, int> noteCountsByTagId;
}
