import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../application/admin_controller.dart';
import '../domain/admin_models.dart';
import 'admin_artwork_panel.dart';
import 'admin_captions_panel.dart';
import 'admin_media_ingestion_panel.dart';
import 'admin_series_panel.dart';
import '../../mood_vibes/presentation/admin_title_mood_vibes_panel.dart';

class AdminTitleEditorScreen extends ConsumerStatefulWidget {
  const AdminTitleEditorScreen({
    required this.titleId,
    required this.role,
    super.key,
  });
  final String titleId;
  final AdminRole role;

  @override
  ConsumerState<AdminTitleEditorScreen> createState() =>
      _AdminTitleEditorScreenState();
}

class _AdminTitleEditorScreenState
    extends ConsumerState<AdminTitleEditorScreen> {
  late Future<(AdminTitleDetail, List<AdminAuditEvent>, bool)> _data;
  bool _busy = false;
  bool _evidenceMutationInFlight = false;

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<(AdminTitleDetail, List<AdminAuditEvent>, bool)> _load() async {
    final repository = ref.read(adminRepositoryProvider);
    // Title data is the critical path. Audit history is supplementary, so a
    // transient audit failure must not turn a valid title into a blank screen.
    final title = await repository.detail(widget.titleId);
    try {
      return (title, await repository.audit(widget.titleId), false);
    } catch (_) {
      return (title, const <AdminAuditEvent>[], true);
    }
  }

  void _reload() => setState(() => _data = _load());

  /// Keeps the currently rendered title usable while an authoritative refresh
  /// runs. A completed mutation must not be reported as failed merely because
  /// this best-effort read happens to fail afterwards.
  Future<void> _refreshAfterMutation() async {
    try {
      final refreshed = await _load();
      if (mounted) {
        setState(() => _data = Future.value(refreshed));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Saved successfully, but the latest data could not be refreshed.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
      if (mounted) {
        await _refreshAfterMutation();
      }
    } on AuthApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_adminActionMessage(error))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The action could not be completed. Check your connection and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Title operations'),
            actions: [
              IconButton(
                tooltip: 'Refresh title',
                onPressed: _reload,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: FutureBuilder<(AdminTitleDetail, List<AdminAuditEvent>, bool)>(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError || snapshot.data == null) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Title details could not be loaded.'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _reload,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                );
              }
              final (title, audit, auditUnavailable) = snapshot.data!;
              return AbsorbPointer(
                absorbing: _busy,
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.large),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1240),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _TitleOperationalHeader(title: title),
                            if (_busy)
                              const Padding(
                                padding: EdgeInsets.only(top: 12),
                                child: LinearProgressIndicator(),
                              ),
                            const SizedBox(height: AppSpacing.extraLarge),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final wide = constraints.maxWidth >= 860;
                                final metadata = _MetadataPanel(
                                  title: title,
                                  editable:
                                      widget.role != AdminRole.rightsReviewer,
                                  onSave: (input) => _run(
                                    () => ref
                                        .read(adminRepositoryProvider)
                                        .updateMetadata(title.id, input),
                                  ),
                                );
                                final rights = _RightsPanel(
                                  title: title,
                                  role: widget.role,
                                  onCreate: () => _showRightsForm(title),
                                  onLifecycle: (action, input) =>
                                      _confirmAndRun(title, action, input),
                                );
                                if (!wide) {
                                  return Column(
                                    children: [
                                      metadata,
                                      const SizedBox(height: 18),
                                      rights,
                                    ],
                                  );
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: metadata),
                                    const SizedBox(width: 18),
                                    Expanded(child: rights),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: AppSpacing.extraLarge),
                            _ComingSoonPanel(
                              title: title,
                              editable: widget.role != AdminRole.rightsReviewer,
                              onSave: (input) => _run(
                                () => ref
                                    .read(adminRepositoryProvider)
                                    .updateComingSoon(title.id, input),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.extraLarge),
                            if (title.kind == 'SERIES') ...[
                              AdminSeriesPanel(
                                title: title,
                                editable:
                                    widget.role != AdminRole.rightsReviewer,
                                onChanged: _refreshAfterMutation,
                              ),
                              const SizedBox(height: AppSpacing.extraLarge),
                            ],
                            if (widget.role == AdminRole.superAdmin) ...[
                              AdminTitleMoodVibesPanel(
                                titleId: title.id,
                                onChanged: _reload,
                              ),
                              const SizedBox(height: AppSpacing.extraLarge),
                            ],
                            AdminArtworkPanel(
                              title: title,
                              editable: widget.role != AdminRole.rightsReviewer,
                              onChanged: _reload,
                            ),
                            const SizedBox(height: AppSpacing.extraLarge),
                            if (title.kind == 'MOVIE') ...[
                              AdminMediaIngestionPanel(
                                titleTarget: AdminCatalogueItem(
                                  id: title.id,
                                  title: title.title,
                                  kind: title.kind,
                                  releaseYear: title.releaseYear,
                                  state: title.state,
                                  rightsStatus: title.evidence.isEmpty
                                      ? 'MISSING'
                                      : title.evidence.first.status,
                                ),
                                editable:
                                    widget.role != AdminRole.rightsReviewer,
                              ),
                              const SizedBox(height: AppSpacing.extraLarge),
                              AdminCaptionsPanel(
                                titleId: title.id,
                                editable:
                                    widget.role != AdminRole.rightsReviewer,
                              ),
                              const SizedBox(height: AppSpacing.extraLarge),
                            ],
                            Text(
                              'Immutable audit timeline',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    color: context.tobyColors.primaryText,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            if (auditUnavailable)
                              Text(
                                'Audit history is temporarily unavailable. Title operations are still available.',
                                style: TextStyle(
                                  color: context.tobyColors.secondaryText,
                                ),
                              )
                            else if (audit.isEmpty)
                              Text(
                                'No administrative actions have been recorded.',
                                style: TextStyle(
                                  color: context.tobyColors.secondaryText,
                                ),
                              )
                            else
                              ...audit.map((event) => _AuditTile(event: event)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _showRightsForm(AdminTitleDetail title) async {
    final licensor = TextEditingController();
    final licence = TextEditingController();
    final territories = TextEditingController(text: 'WORLDWIDE');
    final validFrom = TextEditingController(
      text: DateTime.now().toUtc().toIso8601String(),
    );
    final validUntil = TextEditingController();
    final evidenceRef = TextEditingController();
    final notes = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var submitting = false;
    final submit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Add rights evidence'),
          content: SizedBox(
            width: 560,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Field(
                      controller: licensor,
                      label: 'Licensor or rightsholder',
                    ),
                    _Field(controller: licence, label: 'Licence type'),
                    _Field(
                      controller: territories,
                      label: 'Territories (comma separated)',
                    ),
                    _Field(
                      controller: validFrom,
                      label: 'Valid from (ISO 8601)',
                    ),
                    _Field(
                      controller: validUntil,
                      label: 'Valid until (optional ISO 8601)',
                      required: false,
                    ),
                    _Field(
                      controller: evidenceRef,
                      label: 'Private evidence reference',
                    ),
                    _Field(
                      controller: notes,
                      label: 'Review notes',
                      required: false,
                      maxLines: 3,
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Store only a reference here—never upload a rights document or media binary to PostgreSQL.',
                        style: TextStyle(
                          color: dialogContext.tobyColors.secondaryText,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting
                  ? null
                  : () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () {
                      if (formKey.currentState!.validate()) {
                        setDialogState(() => submitting = true);
                        Navigator.pop(dialogContext, true);
                      }
                    },
              child: const Text('Save evidence'),
            ),
          ],
        ),
      ),
    );
    if (submit == true && !_evidenceMutationInFlight && !_busy) {
      // Allow the dialog route and its Form/TextField dependencies
      // to fully detach before rebuilding the title screen.
      await WidgetsBinding.instance.endOfFrame;

      if (!mounted) return;

      setState(() => _evidenceMutationInFlight = true);
      try {
        await _run(
          () => ref.read(adminRepositoryProvider).createEvidence(title.id, {
            'licensor': licensor.text.trim(),
            'licenceType': licence.text.trim(),
            'permittedTerritories': territories.text
                .split(',')
                .map((value) => value.trim().toUpperCase())
                .where((value) => value.isNotEmpty)
                .toList(),
            'validFrom': DateTime.parse(
              validFrom.text,
            ).toUtc().toIso8601String(),
            if (validUntil.text.trim().isNotEmpty)
              'validUntil': DateTime.parse(
                validUntil.text,
              ).toUtc().toIso8601String(),
            'evidenceRef': evidenceRef.text.trim(),
            if (notes.text.trim().isNotEmpty) 'notes': notes.text.trim(),
          }),
        );
      } finally {
        if (mounted) setState(() => _evidenceMutationInFlight = false);
      }
    }
    await WidgetsBinding.instance.endOfFrame;
    for (final controller in [
      licensor,
      licence,
      territories,
      validFrom,
      validUntil,
      evidenceRef,
      notes,
    ]) {
      controller.dispose();
    }
  }

  Future<void> _confirmAndRun(
    AdminTitleDetail title,
    String action,
    Map<String, dynamic> input,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_actionLabel(action)),
        content: Text(
          'Confirm ${_actionLabel(action).toLowerCase()} for “${title.title}”. This action will be written to the immutable audit history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _run(
        () => ref.read(adminRepositoryProvider).action(title.id, action, input),
      );
    }
  }

  String _actionLabel(String action) => switch (action) {
    'submit-review' => 'Submit for review',
    'approve' => 'Approve rights',
    'reject' => 'Reject rights',
    'publish' => 'Publish title',
    'unpublish' => 'Unpublish title',
    'archive' => 'Archive title',
    'restore' => 'Restore title',
    _ => action,
  };

  String _adminActionMessage(AuthApiException error) {
    // API domain messages are intentionally safe and describe the actionable
    // lifecycle gate. Keep unknown server failures generic.
    switch (error.code) {
      case 'INVALID_STATE':
      case 'INVALID_METADATA':
      case 'INVALID_WINDOW':
      case 'FORBIDDEN':
      case 'NOT_FOUND':
        return error.message;
      default:
        return error.statusCode != null && error.statusCode! >= 500
            ? 'The service is temporarily unavailable. Try again shortly.'
            : 'The action could not be completed. Check your details and try again.';
    }
  }
}

class _TitleOperationalHeader extends StatelessWidget {
  const _TitleOperationalHeader({required this.title});

  final AdminTitleDetail title;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: context.tobyColors.outline.withValues(alpha: 0.72),
      ),
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 14,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.title,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: context.tobyColors.primaryText,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${title.releaseYear} • ${title.maturityRating}',
                style: TextStyle(color: context.tobyColors.secondaryText),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _StatusChip(value: title.kind),
            _StatusChip(value: title.state),
          ],
        ),
      ],
    ),
  );
}

class _MetadataPanel extends StatefulWidget {
  const _MetadataPanel({
    required this.title,
    required this.editable,
    required this.onSave,
  });
  final AdminTitleDetail title;
  final bool editable;
  final Future<void> Function(Map<String, dynamic>) onSave;
  @override
  State<_MetadataPanel> createState() => _MetadataPanelState();
}

class _MetadataPanelState extends State<_MetadataPanel> {
  late final TextEditingController title;
  late final TextEditingController synopsis;
  late final TextEditingController year;
  late final TextEditingController rating;
  late final TextEditingController runtime;
  late final TextEditingController genres;
  final formKey = GlobalKey<FormState>();
  @override
  void initState() {
    super.initState();
    final value = widget.title;
    title = TextEditingController(text: value.title);
    synopsis = TextEditingController(text: value.synopsis);
    year = TextEditingController(text: '${value.releaseYear}');
    rating = TextEditingController(text: value.maturityRating);
    runtime = TextEditingController(
      text: value.runtimeMinutes?.toString() ?? '',
    );
    genres = TextEditingController(text: value.genres.join(', '));
  }

  @override
  void dispose() {
    title.dispose();
    synopsis.dispose();
    year.dispose();
    rating.dispose();
    runtime.dispose();
    genres.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Panel(
    title: 'Metadata',
    child: Form(
      key: formKey,
      child: Column(
        children: [
          _Field(controller: title, label: 'Title', enabled: widget.editable),
          _Field(
            controller: synopsis,
            label: 'Synopsis',
            enabled: widget.editable,
            maxLines: 5,
          ),
          Row(
            children: [
              Expanded(
                child: _Field(
                  controller: year,
                  label: 'Release year',
                  enabled: widget.editable,
                  number: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Field(
                  controller: rating,
                  label: 'Rating',
                  enabled: widget.editable,
                ),
              ),
            ],
          ),
          _Field(
            controller: runtime,
            label: 'Runtime minutes',
            enabled: widget.editable,
            required: false,
            number: true,
          ),
          _Field(
            controller: genres,
            label: 'Genres (comma separated)',
            enabled: widget.editable,
            required: false,
          ),
          if (widget.editable)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () {
                  if (formKey.currentState!.validate()) {
                    widget.onSave({
                      'title': title.text.trim(),
                      'synopsis': synopsis.text.trim(),
                      'releaseYear': int.parse(year.text),
                      'maturityRating': rating.text.trim(),
                      if (runtime.text.trim().isNotEmpty)
                        'runtimeMinutes': int.parse(runtime.text),
                      'genres': genres.text
                          .split(',')
                          .map((value) => value.trim())
                          .where((value) => value.isNotEmpty)
                          .toList(),
                    });
                  }
                },
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save metadata'),
              ),
            ),
        ],
      ),
    ),
  );
}

class _ComingSoonPanel extends StatefulWidget {
  const _ComingSoonPanel({
    required this.title,
    required this.editable,
    required this.onSave,
  });

  final AdminTitleDetail title;
  final bool editable;
  final Future<void> Function(Map<String, dynamic>) onSave;

  @override
  State<_ComingSoonPanel> createState() => _ComingSoonPanelState();
}

class _ComingSoonPanelState extends State<_ComingSoonPanel> {
  late bool _enabled;
  late final TextEditingController _releaseAt;
  late final TextEditingController _message;

  @override
  void initState() {
    super.initState();
    _enabled = widget.title.comingSoonEnabled;
    _releaseAt = TextEditingController(
      text: widget.title.comingSoonReleaseAt?.toUtc().toIso8601String() ?? '',
    );
    _message = TextEditingController(
      text: widget.title.comingSoonMessage ?? '',
    );
  }

  @override
  void dispose() {
    _releaseAt.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canConfigure =
        widget.editable &&
        widget.title.state != 'PUBLISHED' &&
        widget.title.state != 'ARCHIVED';
    return _Panel(
      title: 'Coming Soon',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title.state == 'PUBLISHED'
                ? 'This title is already published and will not appear in Coming Soon.'
                : _enabled
                ? 'This title is scheduled for the viewer Coming Soon feed.'
                : 'This title is not listed in the viewer Coming Soon feed.',
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('List as Coming Soon'),
              subtitle: const Text(
                'Shown to viewers before normal publication.',
              ),
              value: _enabled,
              onChanged: !canConfigure
                  ? null
                  : (value) => setState(() => _enabled = value),
            ),
          ),
          if (_enabled) ...[
            _Field(
              controller: _releaseAt,
              label: 'Expected release (optional ISO 8601)',
              enabled: widget.editable,
              required: false,
            ),
            _Field(
              controller: _message,
              label: 'Display message (optional)',
              enabled: widget.editable,
              required: false,
              maxLines: 2,
            ),
          ],
          if (canConfigure)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () {
                  final releaseText = _releaseAt.text.trim();
                  if (releaseText.isNotEmpty &&
                      DateTime.tryParse(releaseText) == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Enter a valid ISO 8601 release date.'),
                      ),
                    );
                    return;
                  }
                  widget.onSave({
                    'enabled': _enabled,
                    'expectedReleaseAt': _enabled && releaseText.isNotEmpty
                        ? DateTime.parse(releaseText).toUtc().toIso8601String()
                        : null,
                    'message': _enabled && _message.text.trim().isNotEmpty
                        ? _message.text.trim()
                        : null,
                  });
                },
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save Coming Soon'),
              ),
            ),
        ],
      ),
    );
  }
}

class _RightsPanel extends StatelessWidget {
  const _RightsPanel({
    required this.title,
    required this.role,
    required this.onCreate,
    required this.onLifecycle,
  });
  final AdminTitleDetail title;
  final AdminRole role;
  final VoidCallback onCreate;
  final Future<void> Function(String, Map<String, dynamic>) onLifecycle;
  @override
  Widget build(BuildContext context) {
    final canEdit = role != AdminRole.rightsReviewer;
    final canReview =
        role == AdminRole.rightsReviewer || role == AdminRole.superAdmin;
    final canPublish = role != AdminRole.rightsReviewer;
    AdminRightsEvidence? submitted;
    for (final evidence in title.evidence) {
      if (evidence.status == 'SUBMITTED') {
        submitted = evidence;
        break;
      }
    }
    final requirements = title.publicationRequirements;
    return _Panel(
      title: 'Rights and lifecycle',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title.evidence.isEmpty)
            const _RightsEmpty()
          else
            ...title.evidence.map(
              (item) => Card(
                color: context.tobyColors.elevatedSurface,
                surfaceTintColor: Colors.transparent,
                child: ListTile(
                  title: Text(item.licenceType),
                  subtitle: Text(
                    '${item.licensor}\n${item.territories.join(', ')} • ${item.status}',
                  ),
                  isThreeLine: true,
                  trailing: _StatusChip(value: item.status),
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'Publication requirements',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          _RequirementRow(
            met: requirements.metadataComplete,
            label: 'Metadata complete',
          ),
          _RequirementRow(
            met: requirements.availabilityValid,
            label: 'Availability configured',
          ),
          _RequirementRow(
            met: requirements.approvedRights,
            label: 'Rights approved and current',
          ),
          _RequirementRow(
            met: requirements.mediaReady,
            label: title.kind == 'SERIES'
                ? 'Published season has a playable episode'
                : 'Secure movie media is ready',
          ),
          _RequirementRow(
            met: requirements.approved,
            label: 'Title approved for publication',
          ),
          if (requirements.blockers.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...requirements.blockers.map(
              (blocker) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  blocker,
                  style: TextStyle(color: context.tobyColors.secondaryText),
                ),
              ),
            ),
          ],
          if (canPublish &&
              title.state == 'APPROVED' &&
              !requirements.canPublish) ...[
            const SizedBox(height: 8),
            Text(
              'Publishing is unavailable until every requirement above is satisfied.',
              style: TextStyle(color: context.tobyColors.secondaryText),
            ),
          ] else if (canPublish &&
              title.state != 'APPROVED' &&
              title.state != 'PUBLISHED' &&
              title.state != 'ARCHIVED') ...[
            const SizedBox(height: 8),
            Text(
              'Publish becomes available after rights approval.',
              style: TextStyle(color: context.tobyColors.secondaryText),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canEdit)
                OutlinedButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('Add evidence'),
                ),
              if (canEdit &&
                  (title.state == 'DRAFT' || title.state == 'UNPUBLISHED'))
                FilledButton(
                  onPressed: () => onLifecycle('submit-review', const {}),
                  child: const Text('Submit for review'),
                ),
              if (canReview &&
                  title.state == 'IN_REVIEW' &&
                  submitted != null) ...[
                FilledButton(
                  onPressed: () =>
                      onLifecycle('approve', {'evidenceId': submitted!.id}),
                  child: const Text('Approve'),
                ),
                OutlinedButton(
                  onPressed: () => onLifecycle('reject', {
                    'evidenceId': submitted!.id,
                    'reason': 'Rights review rejected',
                  }),
                  child: const Text('Reject'),
                ),
              ],
              if (canPublish && title.state == 'APPROVED')
                FilledButton(
                  onPressed: requirements.canPublish
                      ? () => onLifecycle('publish', const {})
                      : null,
                  child: const Text('Publish'),
                ),

              if (canPublish &&
                  title.state != 'APPROVED' &&
                  title.state != 'PUBLISHED' &&
                  title.state != 'ARCHIVED')
                const FilledButton(onPressed: null, child: Text('Publish')),

              if (canPublish && title.state == 'PUBLISHED')
                OutlinedButton(
                  onPressed: () => onLifecycle('unpublish', const {}),
                  child: const Text('Unpublish'),
                ),

              if (canPublish && title.state == 'ARCHIVED')
                FilledButton(
                  onPressed: () => onLifecycle('restore', const {}),
                  child: const Text('Restore'),
                ),

              if (canPublish &&
                  title.state != 'PUBLISHED' &&
                  title.state != 'ARCHIVED')
                TextButton(
                  onPressed: () => onLifecycle('archive', const {}),
                  child: const Text('Archive'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RequirementRow extends StatelessWidget {
  const _RequirementRow({required this.met, required this.label});

  final bool met;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Icon(
          met ? Icons.check_circle_outline : Icons.radio_button_unchecked,
          size: 18,
          color: met
              ? context.tobyColors.success
              : context.tobyColors.secondaryText,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(label)),
      ],
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: context.tobyColors.layeredSurface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: context.tobyColors.outline.withValues(alpha: 0.62),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.enabled = true,
    this.required = true,
    this.maxLines = 1,
    this.number = false,
  });
  final TextEditingController controller;
  final String label;
  final bool enabled;
  final bool required;
  final int maxLines;
  final bool number;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      enabled: enabled,
      maxLines: maxLines,
      keyboardType: number ? TextInputType.number : null,
      validator: required
          ? (value) => value == null || value.trim().isEmpty
                ? '$label is required'
                : null
          : null,
      decoration: InputDecoration(labelText: label),
    ),
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.value});
  final String value;
  @override
  Widget build(BuildContext context) {
    final normalized = value.replaceAll('_', ' ');
    final upper = value.toUpperCase();
    final color = switch (upper) {
      'PUBLISHED' || 'READY' => context.tobyColors.success,
      'FAILED' || 'ARCHIVED' || 'REJECTED' => context.tobyColors.warning,
      'PROCESSING' ||
      'UPLOADING' ||
      'IN REVIEW' => Theme.of(context).colorScheme.primary,
      _ => context.tobyColors.secondaryText,
    };
    return Semantics(
      label: 'Status $normalized',
      child: Chip(
        avatar: Icon(
          upper == 'PUBLISHED' || upper == 'READY'
              ? Icons.check_circle_outline
              : Icons.info_outline,
          size: 16,
          color: color,
        ),
        label: Text(normalized),
        backgroundColor: color.withValues(alpha: 0.10),
        side: BorderSide(color: color.withValues(alpha: 0.66)),
      ),
    );
  }
}

class _RightsEmpty extends StatelessWidget {
  const _RightsEmpty();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Column(
      children: [
        Icon(
          Icons.gpp_maybe_outlined,
          color: context.tobyColors.secondaryText,
          size: 44,
        ),
        const SizedBox(height: 8),
        Text(
          'No rights evidence. This title remains unavailable to viewers.',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.tobyColors.secondaryText),
        ),
      ],
    ),
  );
}

class _AuditTile extends StatelessWidget {
  const _AuditTile({required this.event});
  final AdminAuditEvent event;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '${event.action} by ${event.actorName}',
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: context.tobyColors.selectedSurface,
        child: Icon(
          Icons.history_rounded,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      title: Text(event.action.replaceAll('_', ' ')),
      subtitle: Text('${event.actorName} • ${event.createdAt.toLocal()}'),
    ),
  );
}
