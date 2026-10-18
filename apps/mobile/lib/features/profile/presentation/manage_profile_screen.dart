import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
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
          appBar: AppBar(title: const Text('Manage Profile')),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.screenHorizontal),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const TobySectionIntro(
                          eyebrow: 'Your identity',
                          title: 'Make it yours',
                          description:
                              'Your photo and name follow you across TOBY TV.',
                        ),
                        Center(
                          child: _photo != null
                              ? ClipOval(
                                  child: Image.memory(
                                    _photo!,
                                    width: 132,
                                    height: 132,
                                    fit: BoxFit.cover,
                                    semanticLabel:
                                        'Selected profile photo preview',
                                  ),
                                )
                              : ProfileAvatar(
                                  identityKey: current.id,
                                  name: _nameController.text,
                                  avatarRef: _removePhoto
                                      ? null
                                      : current.avatarKey,
                                  size: 132,
                                  showBorder: false,
                                ),
                        ),
                        const SizedBox(height: AppSpacing.small),
                        TextButton.icon(
                          onPressed: _saving || _picking ? null : _choosePhoto,
                          icon: const Icon(Icons.add_a_photo_outlined),
                          label: const Text('Change photo'),
                        ),
                        if (!_removePhoto &&
                            (current.avatarKey != null || _photo != null))
                          TextButton(
                            onPressed: _saving || _picking
                                ? null
                                : () => setState(() {
                                    _photo = null;
                                    _removePhoto = true;
                                  }),
                            child: const Text('Remove photo'),
                          ),
                        if (_picking || _saving) ...[
                          const LinearProgressIndicator(),
                          Text(
                            _picking ? 'Preparing photo…' : 'Saving profile…',
                            textAlign: TextAlign.center,
                          ),
                        ] else if (_photo != null || _removePhoto)
                          const Text(
                            'Save profile to confirm your photo change.',
                            textAlign: TextAlign.center,
                          ),
                        const SizedBox(height: AppSpacing.extraLarge),
                        TextFormField(
                          key: const ValueKey('profile-name-field'),
                          controller: _nameController,
                          enabled: !_saving,
                          maxLength: 80,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'Profile name',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final name = value?.trim() ?? '';
                            if (name.isEmpty) {
                              return 'Enter a profile name.';
                            }
                            if (name.runes.length > 80) {
                              return 'Use 80 characters or fewer.';
                            }
                            return null;
                          },
                          onChanged: (_) => setState(() {}),
                          onFieldSubmitted: (_) => _save(),
                        ),
                        const SizedBox(height: AppSpacing.small),
                        TextFormField(
                          key: const ValueKey('profile-bio-field'),
                          controller: _bioController,
                          enabled: !_saving,
                          minLines: 3,
                          maxLines: 5,
                          maxLength: 200,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Public bio (optional)',
                            hintText: 'A short introduction for other viewers',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) => (value?.runes.length ?? 0) > 200
                              ? 'Use 200 characters or fewer.'
                              : null,
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: AppSpacing.small),
                          Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.medium),
                        TobyPrimaryButton(
                          label: 'Save profile',
                          fullWidth: true,
                          isLoading: _saving,
                          onPressed: _save,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
