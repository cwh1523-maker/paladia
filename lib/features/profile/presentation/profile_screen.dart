import 'package:flutter/material.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const Color darkCanvas = Color(0xFF1A1918);
  static const Color darkPanel = Color(0xFF1F1F22);
  static const Color primaryPurple = Color(0xFFC8BCF6);
  static const Color textGrey = Color(0xFFC0BFBD);

  final ProfileRepository _profileRepository = const ProfileRepository();
  final _displayNameController = TextEditingController();
  final _avatarUrlController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  Future<ProfileModel?>? _profileFuture;
  ProfileModel? _profile;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadProfile();
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _avatarUrlController.dispose();
    super.dispose();
  }

  Future<ProfileModel?> _loadProfile() async {
    final profile = await _profileRepository.loadCurrentProfile();
    if (profile != null) {
      _applyProfile(profile);
    }
    return profile;
  }

  void _applyProfile(ProfileModel profile) {
    _profile = profile;
    _displayNameController.text = profile.displayName ?? '';
    _avatarUrlController.text = profile.avatarUrl ?? '';
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);

    try {
      final updated = await _profileRepository.updateCurrentProfile(
        displayName: _displayNameController.text,
        avatarUrl: _avatarUrlController.text,
      );

      if (!mounted) return;

      setState(() {
        _applyProfile(updated);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save profile.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: darkCanvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Profile',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        centerTitle: true,
      ),
      body: FutureBuilder<ProfileModel?>(
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView(
              message: 'Loading profile...',
              textStyle: TextStyle(color: Colors.white70),
              indicatorColor: primaryPurple,
            );
          }

          if (snapshot.hasError) {
            return const ErrorView(
              message: 'Failed to load profile.',
              messageStyle: TextStyle(color: Colors.white70),
            );
          }

          final profile = _profile ?? snapshot.data;
          if (profile == null) {
            return const EmptyState(
              message: 'No active profile session.',
              icon: Icons.account_circle_outlined,
              textStyle: TextStyle(color: Colors.white70),
              iconColor: Colors.white38,
            );
          }

          final sessionUser = Supabase.instance.client.auth.currentUser;
          final provider = (sessionUser?.appMetadata['provider'] as String?) ?? 'email';

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 42,
                      backgroundColor: darkPanel,
                      backgroundImage: _hasRemoteImage(profile.avatarUrl)
                          ? NetworkImage(profile.avatarUrl!)
                          : null,
                      child: _hasRemoteImage(profile.avatarUrl)
                          ? null
                          : Text(
                              profile.initials,
                              style: const TextStyle(
                                color: primaryPurple,
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Text(
                      profile.effectiveDisplayName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      profile.email ?? 'No email available',
                      style: TextStyle(
                        color: textGrey.withValues(alpha: 0.8),
                        fontSize: 14,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildInfoCard(
                    children: [
                      _buildInfoRow('Auth provider', provider),
                      _buildInfoRow(
                        'Profile source',
                        'Supabase profile row',
                      ),
                      _buildInfoRow(
                        'Created',
                        profile.createdAt.toLocal().toString(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Editable Profile',
                    style: TextStyle(
                      color: textGrey.withValues(alpha: 0.85),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildFormCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _displayNameController,
                          style: const TextStyle(color: Colors.white),
                          decoration: _inputDecoration('Display name'),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Display name is required';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _avatarUrlController,
                          style: const TextStyle(color: Colors.white),
                          decoration: _inputDecoration('Avatar URL (optional)'),
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _isSaving ? null : _saveProfile,
                          style: FilledButton.styleFrom(
                            backgroundColor: primaryPurple,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.black,
                                  ),
                                )
                              : const Text('Save profile'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Persistence Rules',
                    style: TextStyle(
                      color: textGrey.withValues(alpha: 0.85),
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildInfoCard(
                    children: const [
                      Text(
                        'Google or email auth can seed the profile, but future edits are stored in Supabase profiles and remain the app source of truth.',
                        style: TextStyle(color: Colors.white70, height: 1.5),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  bool _hasRemoteImage(String? url) {
    final value = url?.trim();
    return value != null &&
        value.isNotEmpty &&
        (value.startsWith('http://') || value.startsWith('https://'));
  }

  Widget _buildFormCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: darkPanel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: child,
    );
  }

  Widget _buildInfoCard({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: darkPanel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(
                color: textGrey.withValues(alpha: 0.8),
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: textGrey.withValues(alpha: 0.7)),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.04),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.white12),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: primaryPurple),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    );
  }
}
