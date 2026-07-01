import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
import 'package:nexus/features/profile/presentation/profile_screen.dart';
import 'package:nexus/features/settings/data/workspace_status_repository.dart';
import 'package:nexus/shared/widgets/nexus_icon.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final ProfileRepository _profileRepository = const ProfileRepository();
  final WorkspaceStatusRepository _statusRepository =
      const WorkspaceStatusRepository();

  late Future<ProfileModel?> _profileFuture;

  @override
  void initState() {
    super.initState();
    _profileFuture = _profileRepository.loadCurrentProfile();
  }

  Future<void> _openProfile() async {
    final updated = await Navigator.push<bool>(
      context,
      _buildSettingsRoute(const ProfileScreen()),
    );
    if (!mounted) return;
    setState(() {
      _profileFuture = _profileRepository.loadCurrentProfile();
    });
    if (updated == true) {
      const tokens = AppThemeTokens.dark;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: tokens.success,
          content: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: Colors.white, size: 18),
              SizedBox(width: 10),
              Expanded(child: Text('Profile updated.')),
            ],
          ),
        ),
      );
    }
  }

  Route<T> _buildSettingsRoute<T>(Widget child) {
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => child,
      transitionDuration: NexusMotion.normal,
      reverseTransitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: NexusMotion.standard,
          reverseCurve: NexusMotion.exit,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.03, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  void _showPlannedMessage(String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label is planned for a later settings slice.'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Color _statusToneColor(WorkspaceStatusTone tone, AppThemeTokens tokens) {
    return switch (tone) {
      WorkspaceStatusTone.success => tokens.success,
      WorkspaceStatusTone.warning => tokens.warning,
      WorkspaceStatusTone.error => tokens.danger,
    };
  }

  IconData _statusToneIcon(WorkspaceStatusTone tone) {
    return switch (tone) {
      WorkspaceStatusTone.success => Icons.check_rounded,
      WorkspaceStatusTone.warning => Icons.priority_high_rounded,
      WorkspaceStatusTone.error => Icons.close_rounded,
    };
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final date =
        '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  Future<void> _openDataAndStorage() async {
    var statusFuture = _statusRepository.load();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        const tokens = AppThemeTokens.dark;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                decoration: BoxDecoration(
                  color: tokens.surfaceRaised,
                  borderRadius: BorderRadius.circular(NexusRadius.sheet),
                  border: Border.all(color: tokens.border),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.34),
                      blurRadius: 22,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: FutureBuilder<WorkspaceStatusSnapshot>(
                  future: statusFuture,
                  builder: (context, snapshot) {
                    final status = snapshot.data;
                    final isLoading =
                        snapshot.connectionState == ConnectionState.waiting;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 42,
                            height: 4,
                            decoration: BoxDecoration(
                              color: tokens.borderStrong.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(
                                NexusRadius.pill,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: tokens.source.withValues(alpha: 0.16),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: NexusIcon(
                                  NexusIcons.data,
                                  color: tokens.source,
                                  size: 23,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Data & Storage',
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    isLoading
                                        ? 'Refreshing connection state...'
                                        : 'Session and service connection state',
                                    style: TextStyle(
                                      color: tokens.textMuted,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Refresh status',
                              onPressed: isLoading
                                  ? null
                                  : () {
                                      setSheetState(() {
                                        statusFuture = _statusRepository.load();
                                      });
                                    },
                              icon: isLoading
                                  ? SizedBox(
                                      width: 19,
                                      height: 19,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: tokens.source,
                                      ),
                                    )
                                  : Icon(
                                      Icons.refresh_rounded,
                                      color: tokens.textSecondary,
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        if (snapshot.hasError)
                          _StatusDetailMessage(
                            tokens: tokens,
                            message: 'Could not refresh workspace status.',
                          )
                        else if (status == null)
                          _StatusDetailMessage(
                            tokens: tokens,
                            message: 'Checking workspace status...',
                            showSpinner: true,
                          )
                        else ...[
                          _StatusDetailRow(
                            tokens: tokens,
                            label: 'Session',
                            state: status.session,
                            color: _statusToneColor(
                              status.session.tone,
                              tokens,
                            ),
                            icon: _statusToneIcon(status.session.tone),
                          ),
                          const SizedBox(height: 10),
                          _StatusDetailRow(
                            tokens: tokens,
                            label: 'Supabase',
                            state: status.supabase,
                            color: _statusToneColor(
                              status.supabase.tone,
                              tokens,
                            ),
                            icon: _statusToneIcon(status.supabase.tone),
                          ),
                          const SizedBox(height: 10),
                          _StatusDetailRow(
                            tokens: tokens,
                            label: 'Backend',
                            state: status.backend,
                            color: _statusToneColor(
                              status.backend.tone,
                              tokens,
                            ),
                            icon: _statusToneIcon(status.backend.tone),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmSignOut() async {
    const tokens = AppThemeTokens.dark;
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
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            decoration: BoxDecoration(
              color: tokens.surfaceRaised,
              borderRadius: BorderRadius.circular(NexusRadius.sheet),
              border: Border.all(color: tokens.border),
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
                      color: tokens.borderStrong.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(NexusRadius.pill),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: tokens.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: tokens.danger.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Icon(
                    Icons.logout_rounded,
                    color: tokens.danger,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'End this device session?',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  accountEmail.isEmpty
                      ? 'You will return to the sign-in screen. Your notes, maps, and profile remain saved in Supabase.'
                      : 'You are signed in as $accountEmail. Logging out only ends this device session. Your notes, maps, and profile remain saved in Supabase.',
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(sheetContext).pop(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: tokens.textPrimary,
                          side: BorderSide(color: tokens.borderStrong),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(sheetContext).pop(true),
                        style: FilledButton.styleFrom(
                          backgroundColor: tokens.danger,
                          foregroundColor: tokens.textPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Logout'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (shouldSignOut != true || !mounted) return;

    try {
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      Navigator.of(
        context,
        rootNavigator: true,
      ).popUntil((route) => route.isFirst);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error logging out: $error'),
          backgroundColor: tokens.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const tokens = AppThemeTokens.dark;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        body: SafeArea(
          child: FutureBuilder<ProfileModel?>(
            future: _profileFuture,
            builder: (context, snapshot) {
              final profile = snapshot.data;
              final user = Supabase.instance.client.auth.currentUser;
              final email = profile?.email ?? user?.email ?? 'No email linked';
              final provider =
                  (user?.appMetadata['provider'] as String?) ?? 'email';

              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: _SettingsHeader(
                        tokens: tokens,
                        profile: profile,
                        email: email,
                        isLoading:
                            snapshot.connectionState == ConnectionState.waiting,
                        onBack: () => Navigator.of(context).pop(),
                        onEditProfile: _openProfile,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      30,
                      20,
                      24 + bottomPadding,
                    ),
                    sliver: SliverList.list(
                      children: [
                        _SettingsSection(
                          tokens: tokens,
                          label: 'Account',
                          children: [
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.mail,
                              iconColor: tokens.brandAccent,
                              title: 'Email',
                              subtitle: email,
                              showChevron: false,
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.shieldCheck,
                              iconColor: tokens.success,
                              title: 'Auth provider',
                              subtitle: provider,
                              showChevron: false,
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.data,
                              iconColor: tokens.brandAccent,
                              title: 'Profile source',
                              subtitle: 'Supabase profile row',
                              showChevron: false,
                            ),
                            if (profile != null)
                              _SettingsRow(
                                tokens: tokens,
                                iconAsset: NexusIcons.calendar,
                                iconColor: tokens.textMuted,
                                title: 'Created',
                                subtitle: _formatDateTime(profile.createdAt),
                                showChevron: false,
                              ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _SettingsSection(
                          tokens: tokens,
                          label: 'App',
                          children: [
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.palette,
                              iconColor: tokens.source,
                              title: 'Appearance / Theme',
                              subtitle:
                                  'Light and dark selection after app-wide theme QA',
                              trailingLabel: 'Locked',
                              onTap: () =>
                                  _showPlannedMessage('Appearance / Theme'),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.bellNotification,
                              iconColor: tokens.brandAccent,
                              title: 'Notifications',
                              subtitle: 'Study reminders and workspace updates',
                              onTap: () => _showPlannedMessage('Notifications'),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.mobileButton,
                              iconColor: tokens.warning,
                              title: 'Haptics',
                              subtitle:
                                  'Touch feedback for confirmations and warnings',
                              onTap: () => _showPlannedMessage('Haptics'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _SettingsSection(
                          tokens: tokens,
                          label: 'Workspace',
                          children: [
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.data,
                              iconColor: tokens.source,
                              title: 'Data & Storage',
                              subtitle:
                                  'Sync state, connection health, and saved maps',
                              onTap: _openDataAndStorage,
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.lock,
                              iconColor: tokens.success,
                              title: 'Privacy',
                              subtitle:
                                  'Sharing, source handling, and account safety',
                              onTap: () => _showPlannedMessage('Privacy'),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.star,
                              iconColor: tokens.studio,
                              title: 'AI / Generation',
                              subtitle:
                                  'Generation defaults without exposing providers',
                              onTap: () =>
                                  _showPlannedMessage('AI / Generation'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _SettingsSection(
                          tokens: tokens,
                          label: 'Nexus',
                          children: [
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.info,
                              iconColor: tokens.brandAccent,
                              title: 'About Nexus',
                              subtitle:
                                  'Version, project context, and help links',
                              onTap: () => _showPlannedMessage('About Nexus'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        _SettingsLogoutTile(
                          tokens: tokens,
                          onTap: _confirmSignOut,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StatusDetailMessage extends StatelessWidget {
  const _StatusDetailMessage({
    required this.tokens,
    required this.message,
    this.showSpinner = false,
  });

  final AppThemeTokens tokens;
  final String message;
  final bool showSpinner;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: tokens.surfaceStrong.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          if (showSpinner)
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: tokens.source,
              ),
            )
          else
            Icon(Icons.info_outline_rounded, color: tokens.warning, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 13,
                height: 1.32,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusDetailRow extends StatelessWidget {
  const _StatusDetailRow({
    required this.tokens,
    required this.label,
    required this.state,
    required this.color,
    required this.icon,
  });

  final AppThemeTokens tokens;
  final String label;
  final WorkspaceStatusState state;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: tokens.surfaceStrong.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.48)),
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: tokens.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            state.label,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader({
    required this.tokens,
    required this.profile,
    required this.email,
    required this.isLoading,
    required this.onBack,
    required this.onEditProfile,
  });

  final AppThemeTokens tokens;
  final ProfileModel? profile;
  final String email;
  final bool isLoading;
  final VoidCallback onBack;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final avatarUrl = profile?.avatarUrl?.trim();
    final hasRemoteImage =
        avatarUrl != null &&
        avatarUrl.isNotEmpty &&
        (avatarUrl.startsWith('http://') || avatarUrl.startsWith('https://'));

    return Column(
      children: [
        Row(
          children: [
            Material(
              color: tokens.surfaceRaised,
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'Back',
                onPressed: onBack,
                icon: Icon(Icons.arrow_back_rounded, color: tokens.textPrimary),
              ),
            ),
            const Spacer(),
            Text(
              'Settings',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            const SizedBox(width: 48),
          ],
        ),
        const SizedBox(height: 26),
        Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 48,
              backgroundColor: tokens.surfaceStrong,
              backgroundImage: hasRemoteImage ? NetworkImage(avatarUrl) : null,
              child: hasRemoteImage
                  ? null
                  : isLoading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: tokens.brandAccent,
                      ),
                    )
                  : Text(
                      profile?.initials ?? 'N',
                      style: TextStyle(
                        color: tokens.notes,
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
            ),
            Positioned(
              right: -3,
              bottom: 2,
              child: Material(
                color: tokens.surfaceStrong,
                shape: CircleBorder(
                  side: BorderSide(color: tokens.borderStrong),
                ),
                child: IconButton(
                  tooltip: 'Edit profile',
                  onPressed: onEditProfile,
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  iconSize: 18,
                  icon: Icon(Icons.edit_rounded, color: tokens.textPrimary),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          profile?.effectiveDisplayName ?? 'Nexus User',
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 21,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          email,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: tokens.textMuted,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.tokens,
    required this.label,
    required this.children,
  });

  final AppThemeTokens tokens;
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 10),
          child: Text(
            label,
            style: TextStyle(
              color: tokens.textMuted,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.surfaceRaised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.border.withValues(alpha: 0.74)),
          ),
          child: Column(
            children: [
              for (var index = 0; index < children.length; index++) ...[
                children[index],
                if (index != children.length - 1)
                  Divider(
                    height: 1,
                    indent: 72,
                    color: tokens.border.withValues(alpha: 0.62),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsLogoutTile extends StatelessWidget {
  const _SettingsLogoutTile({required this.tokens, required this.onTap});

  final AppThemeTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Logout',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            decoration: BoxDecoration(
              color: tokens.danger.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tokens.danger.withValues(alpha: 0.24)),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: tokens.danger.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: NexusIcon(
                      NexusIcons.logOut,
                      color: tokens.danger,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Logout',
                        style: TextStyle(
                          color: tokens.danger,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'End this device session',
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: 12.5,
                          height: 1.25,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: tokens.danger.withValues(alpha: 0.72),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.tokens,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.icon,
    this.iconAsset,
    this.onTap,
    this.trailingLabel,
    this.showChevron = true,
  }) : assert(icon != null || iconAsset != null);

  final AppThemeTokens tokens;
  final IconData? icon;
  final String? iconAsset;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final String? trailingLabel;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: iconAsset == null
                  ? Icon(icon, color: iconColor, size: 22)
                  : NexusIcon(iconAsset!, color: iconColor, size: 22),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 12.5,
                    height: 1.25,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (trailingLabel != null) ...[
            const SizedBox(width: 10),
            Text(
              trailingLabel!,
              style: TextStyle(
                color: tokens.warning,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          if (showChevron) ...[
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              color: tokens.textMuted,
              size: 22,
            ),
          ],
        ],
      ),
    );

    if (onTap == null) {
      return content;
    }

    return Semantics(
      button: true,
      label: '$title setting',
      child: Material(
        color: Colors.transparent,
        child: InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
