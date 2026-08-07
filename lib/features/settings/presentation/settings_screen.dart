import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/app/theme_controller.dart';
import 'package:nexus/features/auth/presentation/legal_document_screen.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
import 'package:nexus/features/profile/presentation/profile_screen.dart';
import 'package:nexus/features/settings/data/workspace_status_repository.dart';
import 'package:nexus/features/settings/presentation/theme_preference_panel.dart';
import 'package:nexus/shared/widgets/nexus_icon.dart';
import 'package:nexus/shared/widgets/nexus_loader.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final ProfileRepository _profileRepository = const ProfileRepository();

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
      final tokens = context.nexusTokens;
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

  Future<void> _openLegalDocument({
    required String title,
    required List<LegalSection> sections,
  }) {
    return Navigator.of(context).push(
      _buildSettingsRoute(
        LegalDocumentScreen(title: title, sections: sections),
      ),
    );
  }

  Future<void> _launch(Uri uri) async {
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (launched) {
        return;
      }
    } catch (_) {
      // Fall through to the user-facing message below.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open this link.')),
    );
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

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final date =
        '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  Future<void> _confirmSignOut() async {
    final tokens = context.nexusTokens;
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
                      ? 'You will return to the sign-in screen. Your study data remains saved to your account.'
                      : 'You are signed in as $accountEmail. Logging out only ends this device session. Your study data remains saved to your account.',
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
                          foregroundColor: tokens.textInverse,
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
    final tokens = context.nexusTokens;
    final themeController = ThemeControllerScope.of(context);
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final overlayStyle = AppTheme.systemOverlayStyleFor(
      tokens,
      Theme.of(context).brightness,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: _SettingsAppBar(
                  tokens: tokens,
                  onBack: () => Navigator.of(context).pop(),
                ),
              ),
              Expanded(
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
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: _SettingsHeader(
                        tokens: tokens,
                        profile: profile,
                        email: email,
                        isLoading:
                            snapshot.connectionState == ConnectionState.waiting,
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
                              title: 'Sign-in provider',
                              subtitle: provider,
                              showChevron: false,
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.userCircle,
                              iconColor: tokens.notes,
                              title: 'Edit profile',
                              subtitle: 'Update your profile and avatar',
                              onTap: _openProfile,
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
                          label: 'Workspace',
                          children: [
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.data,
                              iconColor: tokens.source,
                              title: 'Workspace status',
                              subtitle: 'Check session, storage, and backend',
                              onTap: () => Navigator.of(context).push(
                                _buildSettingsRoute(
                                  const _WorkspaceStatusDetailScreen(),
                                ),
                              ),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.notebook,
                              iconColor: tokens.brandAccent,
                              title: 'Data & storage',
                              subtitle: 'How your study records are saved',
                              onTap: () => Navigator.of(context).push(
                                _buildSettingsRoute(
                                  const _DataStorageDetailScreen(),
                                ),
                              ),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.fileDocument,
                              iconColor: tokens.source,
                              title: 'Source & PDF storage',
                              subtitle: 'Why Studio can reuse saved PDFs',
                              onTap: () => Navigator.of(context).push(
                                _buildSettingsRoute(
                                  const _SourceStorageDetailScreen(),
                                ),
                              ),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.mobileButton,
                              iconColor: tokens.textMuted,
                              title: 'Local preferences',
                              subtitle: 'Device-only UI state',
                              onTap: () => Navigator.of(context).push(
                                _buildSettingsRoute(
                                  const _LocalPreferencesDetailScreen(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _SettingsSection(
                          tokens: tokens,
                          label: 'App controls',
                          children: [
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.star,
                              iconColor: tokens.studio,
                              title: 'AI generation',
                              subtitle: 'Maps, quizzes, slides, and status',
                              onTap: () => Navigator.of(context).push(
                                _buildSettingsRoute(
                                  const _AiGenerationDetailScreen(),
                                ),
                              ),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.bellNotification,
                              iconColor: tokens.textMuted,
                              title: 'Notifications',
                              subtitle: 'In-app status only',
                              trailingLabel: 'Off',
                              onTap: () => Navigator.of(context).push(
                                _buildSettingsRoute(
                                  const _NotificationsDetailScreen(),
                                ),
                              ),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.palette,
                              iconColor: tokens.source,
                              title: 'Appearance',
                              subtitle:
                                  '${themeController.preference.label} display mode',
                              trailingLabel: themeController.preference.label,
                              onTap: () => Navigator.of(context).push(
                                _buildSettingsRoute(
                                  const _AppearanceDetailScreen(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _SettingsSection(
                          tokens: tokens,
                          label: 'Legal',
                          children: [
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.shieldCheck,
                              iconColor: tokens.success,
                              title: 'Terms & Conditions',
                              subtitle: 'Student use and AI output guidance',
                              onTap: () => _openLegalDocument(
                                title: 'Terms & Conditions',
                                sections: paladiaTermsSections,
                              ),
                            ),
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.lock,
                              iconColor: tokens.brandAccent,
                              title: 'Privacy Policy',
                              subtitle: 'Data, sources, AI, and local state',
                              onTap: () => _openLegalDocument(
                                title: 'Privacy Policy',
                                sections: paladiaPrivacySections,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _SettingsSection(
                          tokens: tokens,
                          label: 'About',
                          children: [
                            _SettingsRow(
                              tokens: tokens,
                              iconAsset: NexusIcons.info,
                              iconColor: tokens.brandAccent,
                              title: 'About & support',
                              subtitle: 'Version, contact, and project info',
                              onTap: () => Navigator.of(context).push(
                                _buildSettingsRoute(
                                  _AboutSupportDetailScreen(
                                    onLaunch: _launch,
                                  ),
                                ),
                              ),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkspaceStatusDetailScreen extends StatefulWidget {
  const _WorkspaceStatusDetailScreen();

  @override
  State<_WorkspaceStatusDetailScreen> createState() =>
      _WorkspaceStatusDetailScreenState();
}

class _WorkspaceStatusDetailScreenState
    extends State<_WorkspaceStatusDetailScreen> {
  final WorkspaceStatusRepository _repository =
      const WorkspaceStatusRepository();
  late Future<WorkspaceStatusSnapshot> _statusFuture;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _statusFuture = _repository.load();
  }

  void _refresh() {
    if (_isRefreshing) {
      return;
    }
    final future = _repository.load();
    setState(() {
      _isRefreshing = true;
      _statusFuture = future;
    });
    future.whenComplete(() {
      if (!mounted) return;
      setState(() {
        _isRefreshing = false;
      });
    });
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return _SettingsDetailScreen(
      title: 'Workspace status',
      subtitle: 'Manual connection check for the services Paladia uses.',
      iconAsset: NexusIcons.data,
      iconColor: tokens.source,
      trailing: IconButton(
        tooltip: 'Refresh status',
        onPressed: _isRefreshing ? null : _refresh,
        icon: _isRefreshing
            ? NexusMorphLoader(
                size: NexusLoaderSize.sm,
                color: tokens.source,
              )
            : Icon(Icons.refresh_rounded, color: tokens.textSecondary),
      ),
      children: [
        FutureBuilder<WorkspaceStatusSnapshot>(
          future: _statusFuture,
          builder: (context, snapshot) {
            final status = snapshot.data;
            final isWaiting =
                snapshot.connectionState == ConnectionState.waiting;
            if (snapshot.hasError) {
              return _InfoPanel(
                icon: Icons.error_outline_rounded,
                iconColor: tokens.danger,
                title: 'Could not refresh status',
                body:
                    'Try again after checking your connection. Your local screen state is not affected.',
              );
            }
            if (status == null) {
              return _InfoPanel(
                iconAsset: NexusIcons.refresh,
                iconColor: tokens.source,
                title: 'Checking workspace',
                body: 'Refreshing session, storage, and backend state.',
                isLoading: true,
              );
            }
            return Column(
              children: [
                if (_isRefreshing || isWaiting) ...[
                  _InfoPanel(
                    iconAsset: NexusIcons.refresh,
                    iconColor: tokens.source,
                    title: 'Refreshing status',
                    body: 'Checking session, storage, and backend state.',
                    isLoading: true,
                  ),
                  const SizedBox(height: 12),
                ],
                _StatusDetailRow(
                  tokens: tokens,
                  label: 'Session',
                  state: status.session,
                  color: _statusToneColor(status.session.tone, tokens),
                  icon: _statusToneIcon(status.session.tone),
                ),
                const SizedBox(height: 10),
                _StatusDetailRow(
                  tokens: tokens,
                  label: 'Cloud storage',
                  state: status.supabase,
                  color: _statusToneColor(status.supabase.tone, tokens),
                  icon: _statusToneIcon(status.supabase.tone),
                ),
                const SizedBox(height: 10),
                _StatusDetailRow(
                  tokens: tokens,
                  label: 'AI backend',
                  state: status.backend,
                  color: _statusToneColor(status.backend.tone, tokens),
                  icon: _statusToneIcon(status.backend.tone),
                ),
                const SizedBox(height: 16),
                _InfoPanel(
                  iconAsset: NexusIcons.info,
                  iconColor: tokens.textMuted,
                  title: 'Manual status check',
                  body:
                      'This screen only checks status when opened or refreshed. It does not run constant background monitoring.',
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _DataStorageDetailScreen extends StatelessWidget {
  const _DataStorageDetailScreen();

  @override
  Widget build(BuildContext context) {
    return const _SettingsDetailScreen(
      title: 'Data & storage',
      subtitle: 'How Paladia keeps your study workspace available.',
      iconAsset: NexusIcons.notebook,
      iconColor: NexusColors.brandBlueSoft,
      children: [
        _InfoPanel(
          iconAsset: NexusIcons.note,
          iconColor: NexusColors.noteLavender,
          title: 'Your study records',
          body:
              'Notes, tags, maps, quizzes, and slides are saved with your account so they can be reopened later.',
        ),
        SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.data,
          iconColor: NexusColors.sourceAmber,
          title: 'Cloud-backed workspace',
          body:
              'Paladia stores core study data online. Technical detail: authentication and app records currently use Supabase.',
        ),
        SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.shieldCheck,
          iconColor: NexusColors.success,
          title: 'Account-owned data',
          body:
              'Workspace records are tied to the signed-in account. Signing out only ends this device session.',
        ),
      ],
    );
  }
}

class _SourceStorageDetailScreen extends StatelessWidget {
  const _SourceStorageDetailScreen();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return _SettingsDetailScreen(
      title: 'Source & PDF storage',
      subtitle: 'Why saved sources matter for Studio outputs.',
      iconAsset: NexusIcons.fileDocument,
      iconColor: NexusColors.sourceAmber,
      children: [
        _InfoPanel(
          iconAsset: NexusIcons.fileDocument,
          iconColor: NexusColors.sourceAmber,
          title: 'Saved PDF sources',
          body:
              'When a PDF is linked to a note, Paladia can reopen the reader and reuse the stored text for quiz and slide generation.',
        ),
        SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.star,
          iconColor: NexusColors.studioMagenta,
          title: 'Studio outputs',
          body:
              'Generated maps, quizzes, and slides stay linked to the note they came from, so the Studio tab can show saved outputs again later.',
        ),
        SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.info,
          iconColor: tokens.textMuted,
          title: 'Why reuse sources?',
          body:
              'Reusing saved sources avoids asking you to upload the same file each time you revisit study material.',
        ),
      ],
    );
  }
}

class _LocalPreferencesDetailScreen extends StatelessWidget {
  const _LocalPreferencesDetailScreen();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return _SettingsDetailScreen(
      title: 'Local preferences',
      subtitle: 'Device-only interface state.',
      iconAsset: NexusIcons.mobileButton,
      iconColor: tokens.textMuted,
      children: [
        _InfoPanel(
          iconAsset: NexusIcons.data,
          iconColor: NexusColors.brandBlueSoft,
          title: 'Graph layout',
          body:
              'Home graph positioning is remembered locally so the canvas can reopen in a familiar layout on this device.',
        ),
        SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.info,
          iconColor: NexusColors.sourceAmber,
          title: 'Dismissed hints',
          body:
              'Hints you dismiss stay dismissed on this device. This keeps repeated workflows quieter.',
        ),
        SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.bellNotification,
          iconColor: tokens.textMuted,
          title: 'Floating status position',
          body:
              'The generation status bubble is movable while visible. If position saving is added later, it should stay local-only.',
        ),
      ],
    );
  }
}

class _AiGenerationDetailScreen extends StatelessWidget {
  const _AiGenerationDetailScreen();

  @override
  Widget build(BuildContext context) {
    return const _SettingsDetailScreen(
      title: 'AI generation',
      subtitle: 'How maps, quizzes, and slides are created.',
      iconAsset: NexusIcons.star,
      iconColor: NexusColors.studioMagenta,
      children: [
        _InfoPanel(
          iconAsset: NexusIcons.data,
          iconColor: NexusColors.studioMagenta,
          title: 'Evidence maps',
          body:
              'Maps use the note text to find study relationships and evidence-backed connections.',
        ),
        SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.fileDocument,
          iconColor: NexusColors.sourceAmber,
          title: 'Quizzes and slides',
          body:
              'Quiz and slide generation can use saved PDF source text when available, with note text as the fallback.',
        ),
        SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.bellNotification,
          iconColor: NexusColors.brandBlueSoft,
          title: 'Generation status',
          body:
              'One generation runs at a time. The floating status shows progress, completion, and retry actions while Paladia stays open.',
        ),
      ],
    );
  }
}

class _NotificationsDetailScreen extends StatelessWidget {
  const _NotificationsDetailScreen();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return _SettingsDetailScreen(
      title: 'Notifications',
      subtitle: 'In-app status is available. Native notifications are not enabled yet.',
      iconAsset: NexusIcons.bellNotification,
      iconColor: tokens.textMuted,
      children: [
        _DisabledTogglePanel(tokens: tokens),
        const SizedBox(height: 12),
        const _InfoPanel(
          iconAsset: NexusIcons.star,
          iconColor: NexusColors.studioMagenta,
          title: 'Current behavior',
          body:
              'Paladia currently shows generation progress and completion inside the app through the floating status and review sheets.',
        ),
        const SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.info,
          iconColor: tokens.textMuted,
          title: 'Future use',
          body:
              'Native notifications may become useful later for background generation, import completion, or study reminders.',
        ),
      ],
    );
  }
}

class _AppearanceDetailScreen extends StatelessWidget {
  const _AppearanceDetailScreen();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final themeController = ThemeControllerScope.of(context);
    return _SettingsDetailScreen(
      title: 'Appearance',
      subtitle: 'Choose how Paladia appears on this device.',
      iconAsset: NexusIcons.palette,
      iconColor: tokens.source,
      children: [
        _InfoPanel(
          iconAsset: NexusIcons.palette,
          iconColor: tokens.source,
          title: 'Saved display preference',
          body:
              'Your selection is saved on this device. System default follows your phone settings.',
        ),
        const SizedBox(height: 12),
        ThemePreferencePanel(controller: themeController),
      ],
    );
  }
}

class _AboutSupportDetailScreen extends StatelessWidget {
  const _AboutSupportDetailScreen({
    required this.onLaunch,
  });

  final Future<void> Function(Uri uri) onLaunch;

  @override
  Widget build(BuildContext context) {
    return _SettingsDetailScreen(
      title: 'About & support',
      subtitle: 'Project, version, and contact information.',
      iconAsset: NexusIcons.info,
      iconColor: NexusColors.brandBlueSoft,
      children: [
        const _InfoPanel(
          iconAsset: NexusIcons.info,
          iconColor: NexusColors.brandBlueSoft,
          title: 'Paladia',
          body:
              'Developed by Ben for Diploma in Information Technology, Final Year Project: Paladia.',
        ),
        const SizedBox(height: 12),
        const _InfoPanel(
          iconAsset: NexusIcons.mobileButton,
          iconColor: NexusColors.sourceAmber,
          title: 'App version',
          body: '1.0.0 (1)',
        ),
        const SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.mail,
          iconColor: NexusColors.noteLavender,
          title: 'Contact',
          body: 'Email: cwh1523@gmail.com',
          actionLabel: 'Report an issue',
          onAction: () => onLaunch(
            Uri(
              scheme: 'mailto',
              path: 'cwh1523@gmail.com',
              queryParameters: const {
                'subject': 'Paladia issue report',
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        _InfoPanel(
          iconAsset: NexusIcons.data,
          iconColor: context.nexusTokens.textMuted,
          title: 'GitHub',
          body: 'github.com/cwh1523-maker',
          actionLabel: 'Open GitHub',
          onAction: () => onLaunch(
            Uri.parse('https://github.com/cwh1523-maker'),
          ),
        ),
      ],
    );
  }
}

class _SettingsDetailScreen extends StatelessWidget {
  const _SettingsDetailScreen({
    required this.title,
    required this.subtitle,
    required this.iconAsset,
    required this.iconColor,
    required this.children,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final String iconAsset;
  final Color iconColor;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final overlayStyle = AppTheme.systemOverlayStyleFor(
      tokens,
      Theme.of(context).brightness,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: tokens.canvas,
        body: SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottomPadding),
            children: [
              Row(
                children: [
                  Material(
                    color: tokens.surfaceRaised,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (trailing != null) trailing! else const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 28),
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: NexusIcon(iconAsset, color: iconColor, size: 26),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: TextStyle(
                  color: tokens.textSecondary,
                  fontSize: 14,
                  height: 1.42,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 24),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _DisabledTogglePanel extends StatelessWidget {
  const _DisabledTogglePanel({required this.tokens});

  final AppThemeTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: tokens.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border.withValues(alpha: 0.74)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Native notifications',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Unavailable in this version',
                  style: TextStyle(
                    color: tokens.textMuted,
                    fontSize: 12.5,
                    height: 1.28,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(value: false, onChanged: null),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({
    required this.iconColor,
    required this.title,
    required this.body,
    this.icon,
    this.iconAsset,
    this.isLoading = false,
    this.actionLabel,
    this.onAction,
  }) : assert(icon != null || iconAsset != null);

  final IconData? icon;
  final String? iconAsset;
  final Color iconColor;
  final String title;
  final String body;
  final bool isLoading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nexusTokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
      decoration: BoxDecoration(
        color: tokens.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border.withValues(alpha: 0.74)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: isLoading
                  ? NexusMorphLoader(
                      size: NexusLoaderSize.sm,
                      color: iconColor,
                    )
                  : iconAsset == null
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
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  body,
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: onAction,
                      child: Text(actionLabel!),
                    ),
                  ),
                ],
              ],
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
        color: tokens.surfaceRaised,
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
    required this.onEditProfile,
  });

  final AppThemeTokens tokens;
  final ProfileModel? profile;
  final String email;
  final bool isLoading;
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
                  ? NexusMorphLoader(
                      size: NexusLoaderSize.sm,
                      color: tokens.brandAccent,
                    )
                  : Text(
                      profile?.initials ?? 'P',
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
          profile?.effectiveDisplayName ?? 'Paladia User',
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

class _SettingsAppBar extends StatelessWidget {
  const _SettingsAppBar({required this.tokens, required this.onBack});

  final AppThemeTokens tokens;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: Text(
              'Settings',
              style: TextStyle(
                color: tokens.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Material(
              color: tokens.surfaceRaised,
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'Back',
                onPressed: onBack,
                icon: Icon(Icons.arrow_back_rounded, color: tokens.textPrimary),
              ),
            ),
          ),
        ],
      ),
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
