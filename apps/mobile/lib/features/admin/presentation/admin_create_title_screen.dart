import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/admin_controller.dart';

class AdminCreateTitleScreen extends ConsumerStatefulWidget {
  const AdminCreateTitleScreen({super.key});

  @override
  ConsumerState<AdminCreateTitleScreen> createState() =>
      _AdminCreateTitleScreenState();
}

class _AdminCreateTitleScreenState
    extends ConsumerState<AdminCreateTitleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _synopsis = TextEditingController();
  final _year = TextEditingController(text: '${DateTime.now().year}');
  final _rating = TextEditingController(text: 'PG');
  final _runtime = TextEditingController();
  final _genres = TextEditingController();
  String _kind = 'MOVIE';
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _synopsis.dispose();
    _year.dispose();
    _rating.dispose();
    _runtime.dispose();
    _genres.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final titleId = await ref.read(adminRepositoryProvider).createTitle({
        'kind': _kind,
        'title': _title.text.trim(),
        'synopsis': _synopsis.text.trim(),
        'releaseYear': int.parse(_year.text.trim()),
        'maturityRating': _rating.text.trim(),
        if (_kind == 'MOVIE') 'runtimeMinutes': int.parse(_runtime.text.trim()),
        'genres': _genres.text
            .split(',')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList(),
      });
      if (!mounted) return;
      Navigator.of(context).pop(titleId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'The draft could not be created. Check the details and try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          backgroundColor: context.tobyColors.pageBackground,
          appBar: AppBar(title: const Text('Create title')),
          body: SafeArea(
            top: false,
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.large),
                children: [
                  Text(
                    'New catalogue draft',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: context.tobyColors.primaryText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Create the catalogue record first. It stays private as a draft until secure media, rights and publication checks are complete.',
                    style: TextStyle(color: context.tobyColors.secondaryText),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  _CreatePanel(
                    child: Column(
                      children: [
                        DropdownButtonFormField<String>(
                          key: const ValueKey('admin-create-kind'),
                          initialValue: _kind,
                          decoration: const InputDecoration(labelText: 'Type'),
                          items: const [
                            DropdownMenuItem(
                              value: 'MOVIE',
                              child: Text('Movie'),
                            ),
                            DropdownMenuItem(
                              value: 'SERIES',
                              child: Text('Series'),
                            ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) {
                                  if (value == null) return;
                                  setState(() => _kind = value);
                                },
                        ),
                        const SizedBox(height: 12),
                        _CreateField(
                          key: const ValueKey('admin-create-title'),
                          controller: _title,
                          label: 'Title',
                        ),
                        _CreateField(
                          key: const ValueKey('admin-create-synopsis'),
                          controller: _synopsis,
                          label: 'Synopsis',
                          maxLines: 5,
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _CreateField(
                                key: const ValueKey('admin-create-year'),
                                controller: _year,
                                label: 'Release year',
                                number: true,
                                min: 1888,
                                max: 2200,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _CreateField(
                                key: const ValueKey('admin-create-rating'),
                                controller: _rating,
                                label: 'Rating',
                              ),
                            ),
                          ],
                        ),
                        if (_kind == 'MOVIE')
                          _CreateField(
                            key: const ValueKey('admin-create-runtime'),
                            controller: _runtime,
                            label: 'Runtime minutes',
                            number: true,
                            min: 1,
                            max: 32767,
                          ),
                        _CreateField(
                          key: const ValueKey('admin-create-genres'),
                          controller: _genres,
                          label: 'Genres (comma separated)',
                          required: false,
                          helperText: 'Example: Action, Thriller, Crime',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.tobyColors.infoSurface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.movie_creation_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'After saving, the draft becomes available in Secure media ingestion. Once its Mux video is ready, TOBY TV can generate protected poster and backdrop artwork from the uploaded movie.',
                            style: TextStyle(
                              color: context.tobyColors.secondaryText,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  FilledButton.icon(
                    key: const ValueKey('admin-create-submit'),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_rounded),
                    label: Text(_saving ? 'Creating draft…' : 'Create draft'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CreatePanel extends StatelessWidget {
  const _CreatePanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.large),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: context.tobyColors.outline),
    ),
    child: child,
  );
}

class _CreateField extends StatelessWidget {
  const _CreateField({
    required super.key,
    required this.controller,
    required this.label,
    this.required = true,
    this.maxLines = 1,
    this.number = false,
    this.min,
    this.max,
    this.helperText,
  });

  final TextEditingController controller;
  final String label;
  final bool required;
  final int maxLines;
  final bool number;
  final int? min;
  final int? max;
  final String? helperText;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: number ? TextInputType.number : null,
      validator: (value) {
        final text = value?.trim() ?? '';
        if (required && text.isEmpty) return '$label is required';
        if (text.isEmpty || !number) return null;
        final parsed = int.tryParse(text);
        if (parsed == null) return 'Enter a valid number';
        if (min != null && parsed < min!) return 'Minimum value is $min';
        if (max != null && parsed > max!) return 'Maximum value is $max';
        return null;
      },
      decoration: InputDecoration(labelText: label, helperText: helperText),
    ),
  );
}
