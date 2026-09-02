import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/buttons/toby_primary_button.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../application/viewing_profile_controller.dart';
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
    if (!(_formKey.currentState?.validate() ?? false) || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(viewingProfileControllerProvider.notifier)
          .updateProfile(name: _nameController.text, bio: _bioController.text);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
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

  @override
  Widget build(BuildContext context) {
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
                    const SizedBox(height: AppSpacing.medium),
                    Center(
                      child: ProfileAvatar(
                        name: _nameController.text,
                        avatarRef: widget.profile.avatarKey,
                        size: 132,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.small),
                    Text(
                      'Avatar uploads will be available in a future milestone.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.tobyColors.subduedText,
                      ),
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
  }
}
