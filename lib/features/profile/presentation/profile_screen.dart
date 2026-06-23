import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexus/app/app_theme_tokens.dart';
import 'package:nexus/features/profile/data/profile_avatar_storage_service.dart';
import 'package:nexus/features/profile/data/profile_model.dart';
import 'package:nexus/features/profile/data/profile_repository.dart';
import 'package:nexus/shared/widgets/empty_state.dart';
import 'package:nexus/shared/widgets/error_view.dart';
import 'package:nexus/shared/widgets/loading_view.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const AppThemeTokens _tokens = AppThemeTokens.dark;

  final ProfileRepository _profileRepository = const ProfileRepository();
  final ProfileAvatarStorageService _avatarStorageService =
      const ProfileAvatarStorageService();
  final _displayNameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  Future<ProfileModel?>? _profileFuture;
  ProfileModel? _profile;
  File? _selectedAvatarFile;
  String? _selectedAvatarName;
  String? _selectedRemoteAvatarUrl;
  bool _removeAvatar = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadProfile();
  }

  @override
  void dispose() {
    _displayNameController.dispose();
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
    _selectedAvatarFile = null;
    _selectedAvatarName = null;
    _selectedRemoteAvatarUrl = null;
    _removeAvatar = false;
  }

  Future<void> _saveProfile() async {
    if (_isSaving || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);

    try {
      var avatarUrl = _removeAvatar
          ? null
          : (_selectedRemoteAvatarUrl ?? _profile?.avatarUrl);
      if (_selectedAvatarFile != null) {
        avatarUrl = await _avatarStorageService.uploadAvatar(
          file: _selectedAvatarFile!,
          fileName: _selectedAvatarName ?? 'avatar',
        );
      }

      final updated = await _profileRepository.updateCurrentProfile(
        displayName: _displayNameController.text,
        avatarUrl: avatarUrl,
      );

      if (!mounted) return;

      setState(() {
        _applyProfile(updated);
      });

      Navigator.of(context).pop(true);
    } on ProfileAvatarStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message), backgroundColor: _tokens.danger),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Could not save profile.'),
          backgroundColor: _tokens.danger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _pickPhoto() async {
    if (_isSaving) return;

    final result = await FilePicker.pickFiles(
      type: FileType.image,
      allowMultiple: false,
      withData: false,
    );
    final selected = result?.files.single;
    final selectedPath = selected?.path;
    if (selected == null || selectedPath == null) {
      return;
    }

    final file = File(selectedPath);
    if (!await file.exists()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('The selected image is no longer available.'),
          backgroundColor: _tokens.danger,
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() {
      _selectedAvatarFile = file;
      _selectedAvatarName = selected.name;
      _selectedRemoteAvatarUrl = null;
      _removeAvatar = false;
    });
  }

  void _removePhoto() {
    setState(() {
      _selectedAvatarFile = null;
      _selectedAvatarName = null;
      _selectedRemoteAvatarUrl = null;
      _removeAvatar = true;
    });
  }

  void _useGooglePhoto() {
    final googleAvatarUrl = _googleAvatarUrl();
    if (!_hasRemoteImage(googleAvatarUrl)) {
      return;
    }

    setState(() {
      _selectedAvatarFile = null;
      _selectedAvatarName = null;
      _selectedRemoteAvatarUrl = googleAvatarUrl!.trim();
      _removeAvatar = false;
    });
  }

  String? _googleAvatarUrl() {
    return _profileRepository.currentIdentityAvatarUrl();
  }

  String? _activeRemoteAvatarUrl(ProfileModel profile) {
    if (_removeAvatar) return null;

    return (_selectedRemoteAvatarUrl ?? profile.avatarUrl)?.trim();
  }

  bool _hasRemoteImage(String? url) {
    final value = url?.trim();
    return value != null &&
        value.isNotEmpty &&
        (value.startsWith('http://') || value.startsWith('https://'));
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _tokens.canvas,
        body: SafeArea(
          child: FutureBuilder<ProfileModel?>(
            future: _profileFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return LoadingView(
                  message: 'Loading profile...',
                  textStyle: TextStyle(color: _tokens.textSecondary),
                  indicatorColor: _tokens.notes,
                );
              }

              if (snapshot.hasError) {
                return ErrorView(
                  message: 'Failed to load profile.',
                  messageStyle: TextStyle(color: _tokens.textSecondary),
                );
              }

              final profile = _profile ?? snapshot.data;
              if (profile == null) {
                return EmptyState(
                  message: 'No active profile session.',
                  icon: Icons.account_circle_outlined,
                  textStyle: TextStyle(color: _tokens.textSecondary),
                  iconColor: _tokens.textMuted,
                );
              }

              return Form(
                key: _formKey,
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(child: _buildHeader(profile)),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 26, 24, 32),
                      sliver: SliverList.list(
                        children: [
                          _buildFieldLabel('Display name'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _displayNameController,
                            textInputAction: TextInputAction.next,
                            style: TextStyle(color: _tokens.textPrimary),
                            decoration: _inputDecoration('Display name'),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Display name is required';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 22),
                          _buildFieldLabel('Profile photo'),
                          const SizedBox(height: 8),
                          _buildPhotoPicker(profile),
                          const SizedBox(height: 12),
                          Text(
                            'Choose an image from this device. Leave empty to show initials.',
                            style: TextStyle(
                              color: _tokens.textMuted,
                              fontSize: 12.5,
                              height: 1.35,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 28),
                          FilledButton(
                            onPressed: _isSaving ? null : _saveProfile,
                            style: FilledButton.styleFrom(
                              backgroundColor: _tokens.notes,
                              foregroundColor: const Color(0xFF17171B),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  NexusRadius.lg,
                                ),
                              ),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF17171B),
                                    ),
                                  )
                                : const Text('Save profile'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ProfileModel profile) {
    final avatarUrl = _activeRemoteAvatarUrl(profile);
    final hasLocalImage = _selectedAvatarFile != null;
    final hasRemoteImage = !hasLocalImage && _hasRemoteImage(avatarUrl);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _tokens.canvas,
            _tokens.surfaceTint.withValues(alpha: 0.84),
            _tokens.notes.withValues(alpha: 0.18),
          ],
          stops: const [0, 0.62, 1],
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).pop(false),
                icon: Icon(
                  Icons.arrow_back_rounded,
                  color: _tokens.textPrimary,
                ),
              ),
              Expanded(
                child: Text(
                  'Edit Profile',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _tokens.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Save profile',
                onPressed: _isSaving ? null : _saveProfile,
                icon: Icon(
                  Icons.check_rounded,
                  color: _isSaving ? _tokens.textMuted : _tokens.notes,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 58,
                backgroundColor: _tokens.surfaceStrong,
                backgroundImage: hasLocalImage
                    ? FileImage(_selectedAvatarFile!)
                    : hasRemoteImage
                    ? NetworkImage(avatarUrl!)
                    : null,
                child: hasLocalImage || hasRemoteImage
                    ? null
                    : Text(
                        profile.initials,
                        style: TextStyle(
                          color: _tokens.notes,
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
              ),
              Positioned(
                right: 1,
                bottom: 4,
                child: Material(
                  color: _tokens.notes,
                  shape: CircleBorder(
                    side: BorderSide(color: _tokens.canvas, width: 2),
                  ),
                  child: IconButton(
                    tooltip: 'Choose photo',
                    constraints: const BoxConstraints.tightFor(
                      width: 42,
                      height: 42,
                    ),
                    iconSize: 19,
                    onPressed: _pickPhoto,
                    icon: const Icon(
                      Icons.camera_alt_rounded,
                      color: Color(0xFF17171B),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            profile.effectiveDisplayName,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _tokens.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          if ((profile.email ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              profile.email!,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _tokens.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: TextStyle(
        color: _tokens.textPrimary,
        fontSize: 13.5,
        fontWeight: FontWeight.w800,
      ),
    );
  }

  Widget _buildPhotoPicker(ProfileModel profile) {
    final activeRemoteAvatarUrl = _activeRemoteAvatarUrl(profile);
    final googleAvatarUrl = _googleAvatarUrl();
    final hasSavedPhoto = _hasRemoteImage(activeRemoteAvatarUrl);
    final hasSelectedPhoto = _selectedAvatarFile != null;
    final hasPhoto = hasSavedPhoto || hasSelectedPhoto;
    final isGooglePhoto =
        !hasSelectedPhoto &&
        _hasRemoteImage(googleAvatarUrl) &&
        activeRemoteAvatarUrl == googleAvatarUrl?.trim();
    final canUseGooglePhoto =
        _hasRemoteImage(googleAvatarUrl) &&
        (hasSelectedPhoto || activeRemoteAvatarUrl != googleAvatarUrl?.trim());
    final statusText = hasSelectedPhoto
        ? (_selectedAvatarName ?? 'Selected image')
        : isGooglePhoto
        ? 'Google profile photo'
        : hasSavedPhoto
        ? 'Current profile photo'
        : 'Initials are shown';

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      decoration: BoxDecoration(
        color: _tokens.surfaceRaised,
        borderRadius: BorderRadius.circular(NexusRadius.lg),
        border: Border.all(color: _tokens.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: hasPhoto
                  ? _tokens.notes.withValues(alpha: 0.18)
                  : _tokens.surfaceStrong,
              shape: BoxShape.circle,
            ),
            child: Icon(
              hasPhoto ? Icons.image_rounded : Icons.person_rounded,
              color: hasPhoto ? _tokens.notes : _tokens.textMuted,
              size: 21,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  statusText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _tokens.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'JPG, PNG, WebP, or GIF up to 5 MB',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _tokens.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (canUseGooglePhoto) ...[
                  const SizedBox(height: 7),
                  InkWell(
                    onTap: _isSaving ? null : _useGooglePhoto,
                    borderRadius: BorderRadius.circular(NexusRadius.sm),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.account_circle_rounded,
                            color: _tokens.notes,
                            size: 15,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Use Google photo',
                            style: TextStyle(
                              color: _tokens.notes,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            tooltip: 'Choose photo',
            onPressed: _isSaving ? null : _pickPhoto,
            icon: Icon(Icons.photo_library_rounded, color: _tokens.notes),
          ),
          if (hasPhoto)
            IconButton(
              tooltip: 'Remove photo',
              onPressed: _isSaving ? null : _removePhoto,
              icon: Icon(Icons.close_rounded, color: _tokens.textMuted),
            ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: _tokens.textMuted),
      filled: true,
      fillColor: _tokens.surfaceRaised,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(NexusRadius.lg),
        borderSide: BorderSide(color: _tokens.border.withValues(alpha: 0.7)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(NexusRadius.lg),
        borderSide: BorderSide(color: _tokens.notes, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(NexusRadius.lg),
        borderSide: BorderSide(color: _tokens.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(NexusRadius.lg),
        borderSide: BorderSide(color: _tokens.danger, width: 1.4),
      ),
    );
  }
}
