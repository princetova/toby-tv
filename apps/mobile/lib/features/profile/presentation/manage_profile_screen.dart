import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_radius.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../application/viewing_profile_controller.dart';
import '../data/profile_avatar_upload.dart';
import '../domain/viewing_profile.dart';
import 'widgets/profile_avatar.dart';

class ManageProfileScreen extends ConsumerStatefulWidget {
  const ManageProfileScreen({required this.profile, super.key});

  final ViewingProfile profile;

  @override
  ConsumerState<ManageProfileScreen> createState() =>
      _ManageProfileScreenState();
}

class _ManageProfileScreenState extends ConsumerState<ManageProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  var _saving = false;
  var _picking = false;
  var _removePhoto = false;
  Uint8List? _photo;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.name);
    _bioController = TextEditingController(text: widget.profile.bio);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _saving || _picking) {
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final controller = ref.read(viewingProfileControllerProvider.notifier);
      if (_photo case final photo?) {
        await controller.uploadAvatar(photo);
        if (!mounted) return;
        setState(() => _photo = null);
      } else if (_removePhoto) {
        await controller.removeAvatar();
        if (!mounted) return;
        setState(() => _removePhoto = false);
      }
      await ref
          .read(viewingProfileControllerProvider.notifier)
          .updateProfile(name: _nameController.text, bio: _bioController.text);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on AuthApiException {
      if (mounted) {
        setState(() => _error = 'We couldn’t update your profile. Try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to update your profile. Try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _choosePhoto() async {
    if (_picking || _saving) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final photo = await ref.read(profilePhotoPickerProvider).pick();
      if (mounted && photo != null) {
        setState(() {
          _photo = photo;
          _removePhoto = false;
        });
      }
    } on AuthApiException {
      if (mounted) {
        setState(() => _error = 'This photo could not be selected. Try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'This photo could not be opened. Try another image.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current =
        ref.watch(viewingProfileControllerProvider).value ?? widget.profile;
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          key: const ValueKey('manage-profile-surface'),
          backgroundColor: context.tobyColors.pageBackground,
          appBar: AppBar(title: const Text('Manage Profile')),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 760;
                final horizontal = wide
                    ? AppSpacing.desktopHorizontal
                    : AppSpacing.screenHorizontal;
                final identity = _ProfileIdentityPanel(
                  current: current,
                  displayName: _nameController.text.trim(),
                  selectedPhoto: _photo,
                  removePhoto: _removePhoto,
                  picking: _picking,
                  saving: _saving,
                  onChoosePhoto: _choosePhoto,
                  onRemovePhoto:
                      !_removePhoto &&
                          (current.avatarKey != null || _photo != null)
                      ? () => setState(() {
                          _photo = null;
                          _removePhoto = true;
                        })
                      : null,
                );
                final details = _ProfileDetailsPanel(
                  formKey: _formKey,
                  nameController: _nameController,
                  bioController: _bioController,
                  saving: _saving,
                  picking: _picking,
                  error: _error,
                  onChanged: () => setState(() {}),
                  onSave: _save,
                );
                return SingleChildScrollView(
                  key: const ValueKey('manage-profile-scroll'),
                  padding: EdgeInsets.fromLTRB(
                    horizontal,
                    AppSpacing.medium,
                    horizontal,
                    AppSpacing.extraLarge,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const TobySectionIntro(
                            eyebrow: 'Viewing profile',
                            title: 'Your space. Your identity.',
                            description:
                                'Choose how you appear across comments, reviews, messages and shared activity.',
                          ),
                          if (wide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(width: 320, child: identity),
                                const SizedBox(width: AppSpacing.large),
                                Expanded(child: details),
                              ],
                            )
                          else ...[
                            identity,
                            const SizedBox(height: AppSpacing.medium),
                            details,
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _ProfileIdentityPanel extends StatelessWidget {
  const _ProfileIdentityPanel({
    required this.current,
    required this.displayName,
    required this.selectedPhoto,
    required this.removePhoto,
    required this.picking,
    required this.saving,
    required this.onChoosePhoto,
    required this.onRemovePhoto,
  });

  final ViewingProfile current;
  final String displayName;
  final Uint8List? selectedPhoto;
  final bool removePhoto;
  final bool picking;
  final bool saving;
  final VoidCallback onChoosePhoto;
  final VoidCallback? onRemovePhoto;

  @override
  Widget build(BuildContext context) {
    final name = displayName.isEmpty ? current.name : displayName;
    final busy = picking || saving;
    return Container(
      key: const ValueKey('manage-profile-identity-panel'),
      padding: const EdgeInsets.all(AppSpacing.large),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.22),
            context.tobyColors.layeredSurface,
            context.tobyColors.pageBackground,
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.hero),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.24),
        ),
      ),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.24),
                  ),
                ),
                child: selectedPhoto != null
                    ? ClipOval(
                        child: Image.memory(
                          selectedPhoto!,
                          width: 136,
                          height: 136,
                          fit: BoxFit.cover,
                          semanticLabel: 'Selected profile photo preview',
                        ),
                      )
                    : ProfileAvatar(
                        identityKey: current.id,
                        name: name,
                        avatarRef: removePhoto ? null : current.avatarKey,
                        size: 136,
                        showBorder: false,
                      ),
              ),
              Positioned(
                right: -4,
                bottom: 4,
                child: IconButton.filled(
                  key: const ValueKey('change-profile-photo'),
                  tooltip: 'Change profile photo',
                  onPressed: busy ? null : onChoosePhoto,
                  icon: picking
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_camera_outlined),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.medium),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.extraSmall),
          Text(
            'Visible to other TOBY TV viewers',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.tobyColors.secondaryText,
            ),
          ),
          const SizedBox(height: AppSpacing.medium),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.small,
            runSpacing: AppSpacing.small,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : onChoosePhoto,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Change photo'),
              ),
              if (onRemovePhoto != null)
                TextButton(
                  onPressed: busy ? null : onRemovePhoto,
                  child: const Text('Remove photo'),
                ),
            ],
          ),
          if (picking || saving) ...[
            const SizedBox(height: AppSpacing.medium),
            const LinearProgressIndicator(),
            const SizedBox(height: AppSpacing.small),
            Text(picking ? 'Preparing photo…' : 'Saving profile…'),
          ] else if (selectedPhoto != null || removePhoto) ...[
            const SizedBox(height: AppSpacing.medium),
            _ProfileNotice(
              icon: Icons.info_outline_rounded,
              message: 'Save profile to confirm your photo change.',
            ),
          ],
        ],
      ),
    );
  }
}

class _ProfileDetailsPanel extends StatelessWidget {
  const _ProfileDetailsPanel({
    required this.formKey,
    required this.nameController,
    required this.bioController,
    required this.saving,
    required this.picking,
    required this.error,
    required this.onChanged,
    required this.onSave,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final TextEditingController bioController;
  final bool saving;
  final bool picking;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('manage-profile-details-panel'),
    padding: const EdgeInsets.all(AppSpacing.large),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(AppRadius.large),
      border: Border.all(color: context.tobyColors.subtleBorder),
    ),
    child: Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _ProfileSectionIcon(icon: Icons.badge_outlined),
              const SizedBox(width: AppSpacing.compact),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Public identity',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      'Keep it recognizable and uniquely yours.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.tobyColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.large),
          TextFormField(
            key: const ValueKey('profile-name-field'),
            controller: nameController,
            enabled: !saving,
            maxLength: 80,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Profile name',
              hintText: 'How viewers should know you',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            validator: (value) {
              final name = value?.trim() ?? '';
              if (name.isEmpty) return 'Enter a profile name.';
              if (name.runes.length > 80) {
                return 'Use 80 characters or fewer.';
              }
              return null;
            },
            onChanged: (_) => onChanged(),
          ),
          const SizedBox(height: AppSpacing.small),
          TextFormField(
            key: const ValueKey('profile-bio-field'),
            controller: bioController,
            enabled: !saving,
            minLines: 4,
            maxLines: 6,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Public bio (optional)',
              hintText: 'Share a little about your taste in film and TV',
              alignLabelWithHint: true,
            ),
            validator: (value) => (value?.runes.length ?? 0) > 200
                ? 'Use 200 characters or fewer.'
                : null,
          ),
          const SizedBox(height: AppSpacing.small),
          const _ProfileNotice(
            icon: Icons.visibility_outlined,
            message:
                'Your name, photo and bio may appear with comments, reviews and messages.',
          ),
          if (error != null) ...[
            const SizedBox(height: AppSpacing.medium),
            _ProfileNotice(
              key: const ValueKey('manage-profile-error'),
              icon: Icons.error_outline_rounded,
              message: error!,
              error: true,
            ),
          ],
          const SizedBox(height: AppSpacing.large),
          TobyPrimaryButton(
            label: 'Save profile',
            fullWidth: true,
            isLoading: saving,
            onPressed: picking ? null : onSave,
          ),
        ],
      ),
    ),
  );
}

class _ProfileSectionIcon extends StatelessWidget {
  const _ProfileSectionIcon({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(AppRadius.medium),
    ),
    child: Icon(icon, color: Theme.of(context).colorScheme.primary),
  );
}

class _ProfileNotice extends StatelessWidget {
  const _ProfileNotice({
    required this.icon,
    required this.message,
    this.error = false,
    super.key,
  });

  final IconData icon;
  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final color = error
        ? Theme.of(context).colorScheme.error
        : context.tobyColors.secondaryText;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.compact),
      decoration: BoxDecoration(
        color: error
            ? Theme.of(context).colorScheme.error.withValues(alpha: 0.08)
            : context.tobyColors.infoSurface,
        borderRadius: BorderRadius.circular(AppRadius.medium),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpacing.small),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
