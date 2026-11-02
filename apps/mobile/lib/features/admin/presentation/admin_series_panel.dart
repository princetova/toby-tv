import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../application/admin_controller.dart';
import '../domain/admin_models.dart';
import 'admin_captions_panel.dart';
import 'admin_media_ingestion_panel.dart';

class AdminSeriesPanel extends ConsumerStatefulWidget {
  const AdminSeriesPanel({
    required this.title,
    required this.editable,
    required this.onChanged,
    super.key,
  });

  final AdminTitleDetail title;
  final bool editable;
  final Future<void> Function() onChanged;

  @override
  ConsumerState<AdminSeriesPanel> createState() => _AdminSeriesPanelState();
}

class _AdminSeriesPanelState extends ConsumerState<AdminSeriesPanel> {
  late Future<List<AdminSeason>> _seasons;
  final Set<String> _expandedSeasonIds = <String>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _seasons = _load();
  }

  Future<List<AdminSeason>> _load() =>
      ref.read(adminSeriesRepositoryProvider).seasons(widget.title.id);

  void _reload() {
    setState(() => _seasons = _load());
    unawaited(widget.onChanged());
  }

  Future<void> _refreshAfterMutation() async {
    try {
      final refreshed = await _load();
      if (mounted) {
        setState(() => _seasons = Future.value(refreshed));
      }
      await widget.onChanged();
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

  Future<void> _run<T>(
    Future<T> Function() operation, {
    Future<void> Function(T result)? onSuccess,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await operation();
      if (!mounted) return;
      await onSuccess?.call(result);
      if (mounted) await _refreshAfterMutation();
    } on AuthApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The series update could not be completed.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _seasonForm([AdminSeason? season]) async {
    final number = TextEditingController(text: season?.seasonNumber.toString());
    final title = TextEditingController(text: season?.title ?? '');
    final synopsis = TextEditingController(text: season?.synopsis ?? '');
    final availableFrom = TextEditingController(
      text: season?.availableFrom?.toIso8601String() ?? '',
    );
    final availableUntil = TextEditingController(
      text: season?.availableUntil?.toIso8601String() ?? '',
    );
    final formKey = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(season == null ? 'Add season' : 'Edit season'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const ValueKey('admin-season-number'),
                controller: number,
                keyboardType: TextInputType.number,
                // Reject non-digits instead of stripping them: pasting S1E1
                // must not silently become season 11.
                inputFormatters: [
                  TextInputFormatter.withFunction((oldValue, newValue) {
                    return RegExp(r'^\d*$').hasMatch(newValue.text)
                        ? newValue
                        : oldValue;
                  }),
                ],
                decoration: const InputDecoration(labelText: 'Season number'),
                validator: (value) {
                  final parsed = int.tryParse(value?.trim() ?? '');
                  return parsed == null || parsed <= 0
                      ? 'Enter a valid season number'
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('admin-season-title'),
                controller: title,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (value) => (value?.trim().isEmpty ?? true)
                    ? 'Enter a season title'
                    : null,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: synopsis,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Synopsis (optional)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: availableFrom,
                keyboardType: TextInputType.datetime,
                decoration: const InputDecoration(
                  labelText: 'Available from (optional ISO 8601)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: availableUntil,
                keyboardType: TextInputType.datetime,
                decoration: const InputDecoration(
                  labelText: 'Available until (optional ISO 8601)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      final input = {
        'seasonNumber': int.parse(number.text),
        'title': title.text.trim(),
        if (synopsis.text.trim().isNotEmpty) 'synopsis': synopsis.text.trim(),
        if (availableFrom.text.trim().isNotEmpty)
          'availableFrom': availableFrom.text.trim(),
        if (availableUntil.text.trim().isNotEmpty)
          'availableUntil': availableUntil.text.trim(),
      };
      await _run(
        () => season == null
            ? ref
                  .read(adminSeriesRepositoryProvider)
                  .createSeason(widget.title.id, input)
            : ref
                  .read(adminSeriesRepositoryProvider)
                  .updateSeason(widget.title.id, season.id, input),
      );
    }
    await WidgetsBinding.instance.endOfFrame;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final controller in [
        number,
        title,
        synopsis,
        availableFrom,
        availableUntil,
      ]) {
        controller.dispose();
      }
    });
  }

  Future<void> _episodeForm(AdminSeason season, [AdminEpisode? episode]) async {
    final number = TextEditingController(
      text: episode?.episodeNumber.toString(),
    );
    final title = TextEditingController(text: episode?.title ?? '');
    final synopsis = TextEditingController(text: episode?.synopsis ?? '');
    final runtime = TextEditingController(
      text: episode?.runtimeMinutes.toString(),
    );
    final availableFrom = TextEditingController(
      text: episode?.availableFrom?.toIso8601String() ?? '',
    );
    final availableUntil = TextEditingController(
      text: episode?.availableUntil?.toIso8601String() ?? '',
    );
    final formKey = GlobalKey<FormState>();
    String? optionalIsoDate(String? value) {
      final trimmed = value?.trim() ?? '';
      if (trimmed.isEmpty) return null;
      return DateTime.tryParse(trimmed) == null
          ? 'Enter an ISO 8601 date or leave this blank'
          : null;
    }

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(episode == null ? 'Add episode' : 'Edit episode'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const ValueKey('admin-episode-number'),
                  controller: number,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Episode number',
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    return parsed == null || parsed <= 0
                        ? 'Enter a valid episode number'
                        : null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('admin-episode-title'),
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Title'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Enter an episode title'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('admin-episode-synopsis'),
                  controller: synopsis,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Synopsis'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Enter an episode synopsis'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('admin-episode-runtime'),
                  controller: runtime,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Runtime (minutes)',
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    return parsed == null || parsed <= 0
                        ? 'Enter a valid runtime'
                        : null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: availableFrom,
                  keyboardType: TextInputType.datetime,
                  decoration: const InputDecoration(
                    labelText: 'Available from (optional ISO 8601)',
                  ),
                  validator: optionalIsoDate,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: availableUntil,
                  keyboardType: TextInputType.datetime,
                  decoration: const InputDecoration(
                    labelText: 'Available until (optional ISO 8601)',
                  ),
                  validator: optionalIsoDate,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      final input = {
        'episodeNumber': int.parse(number.text),
        'title': title.text.trim(),
        'synopsis': synopsis.text.trim(),
        'runtimeMinutes': int.parse(runtime.text),
        if (availableFrom.text.trim().isNotEmpty)
          'availableFrom': availableFrom.text.trim(),
        if (availableUntil.text.trim().isNotEmpty)
          'availableUntil': availableUntil.text.trim(),
      };
      if (episode == null) {
        await _run<AdminEpisode>(
          () => ref
              .read(adminSeriesRepositoryProvider)
              .createEpisode(widget.title.id, season.id, input),
          onSuccess: (created) => _appendCreatedEpisode(season.id, created),
        );
      } else {
        await _run(
          () => ref
              .read(adminSeriesRepositoryProvider)
              .updateEpisode(widget.title.id, season.id, episode.id, input),
        );
      }
    }
    await WidgetsBinding.instance.endOfFrame;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final controller in [
        number,
        title,
        synopsis,
        runtime,
        availableFrom,
        availableUntil,
      ]) {
        controller.dispose();
      }
    });
  }

  Future<void> _appendCreatedEpisode(
    String seasonId,
    AdminEpisode created,
  ) async {
    final seasons = await _seasons;
    if (!mounted) return;
    final updated = seasons
        .map(
          (season) => season.id != seasonId
              ? season
              : AdminSeason(
                  id: season.id,
                  seriesId: season.seriesId,
                  seasonNumber: season.seasonNumber,
                  title: season.title,
                  state: season.state,
                  synopsis: season.synopsis,
                  availableFrom: season.availableFrom,
                  availableUntil: season.availableUntil,
                  episodes:
                      [
                        ...season.episodes.where(
                          (item) => item.id != created.id,
                        ),
                        created,
                      ]..sort(
                        (left, right) =>
                            left.episodeNumber.compareTo(right.episodeNumber),
                      ),
                ),
        )
        .toList(growable: false);
    setState(() => _seasons = Future.value(updated));
  }

  Future<void> _action(String path, String action) => _run(
    () => ref.read(adminSeriesRepositoryProvider).childAction(path, action),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('admin-series-panel'),
      padding: const EdgeInsets.all(AppSpacing.large),
      decoration: BoxDecoration(
        color: context.tobyColors.layeredSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Seasons & episodes',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (widget.editable)
                FilledButton.icon(
                  key: const ValueKey('admin-add-season'),
                  onPressed: _busy ? null : _seasonForm,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add season'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Series media is uploaded from each episode. Publish a ready episode, then its season, before publishing the series.',
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<AdminSeason>>(
            future: _seasons,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return TextButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry seasons'),
                );
              }
              final seasons = snapshot.data ?? const [];
              if (seasons.isEmpty) {
                return const Text(
                  'No seasons yet. Add the first season to begin.',
                );
              }
              return Column(
                children: seasons
                    .map((season) => _seasonTile(season))
                    .toList(growable: false),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _seasonTile(AdminSeason season) => Material(
    color: Colors.transparent,
    child: ExpansionTile(
      key: ValueKey('admin-season-${season.id}'),
      initiallyExpanded: _expandedSeasonIds.contains(season.id),
      onExpansionChanged: (expanded) {
        setState(() {
          if (expanded) {
            _expandedSeasonIds.add(season.id);
          } else {
            _expandedSeasonIds.remove(season.id);
          }
        });
      },
      title: Text('Season ${season.seasonNumber} — ${season.title}'),
      subtitle: Text('${season.episodes.length} episodes • ${season.state}'),
      trailing: widget.editable
          ? PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') {
                  _seasonForm(season);
                } else {
                  _action('${widget.title.id}/seasons/${season.id}', value);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'publish', child: Text('Publish')),
                PopupMenuItem(value: 'unpublish', child: Text('Unpublish')),
                PopupMenuItem(value: 'archive', child: Text('Archive')),
              ],
            )
          : null,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        if (widget.editable)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: ValueKey('admin-add-episode-${season.id}'),
              onPressed: _busy ? null : () => _episodeForm(season),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add episode'),
            ),
          ),
        ...season.episodes.map((episode) => _episodeTile(season, episode)),
      ],
    ),
  );

  Widget _episodeTile(AdminSeason season, AdminEpisode episode) => Material(
    color: Colors.transparent,
    child: ExpansionTile(
      key: ValueKey('admin-episode-${episode.id}'),
      title: Text('Episode ${episode.episodeNumber} — ${episode.title}'),
      subtitle: Text(
        '${episode.runtimeMinutes} min • ${episode.state} • ${episode.playbackReady ? 'Media ready' : 'No media'}',
      ),
      trailing: widget.editable
          ? PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') {
                  _episodeForm(season, episode);
                } else {
                  _action(
                    '${widget.title.id}/seasons/${season.id}/episodes/${episode.id}',
                    value,
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'publish', child: Text('Publish')),
                PopupMenuItem(value: 'unpublish', child: Text('Unpublish')),
                PopupMenuItem(value: 'archive', child: Text('Archive')),
              ],
            )
          : null,
      children: [
        if (widget.editable)
          AdminMediaIngestionPanel(
            key: ValueKey('admin-episode-ingestion-${episode.id}'),
            episodeTarget: AdminEpisodeIngestionTarget(
              title: AdminCatalogueItem(
                id: widget.title.id,
                title:
                    '${widget.title.title} • S${season.seasonNumber} E${episode.episodeNumber}',
                kind: 'SERIES',
                releaseYear: widget.title.releaseYear,
                state: episode.state,
                rightsStatus: 'INHERITED',
              ),
              seasonId: season.id,
              episodeId: episode.id,
            ),
          ),
        if (widget.editable) ...[
          const SizedBox(height: AppSpacing.large),
          AdminCaptionsPanel(
            key: ValueKey('admin-episode-captions-${episode.id}'),
            titleId: widget.title.id,
            seasonId: season.id,
            episodeId: episode.id,
            episodeLabel:
                'S${season.seasonNumber} E${episode.episodeNumber} · ${episode.title}',
            editable: true,
          ),
        ],
      ],
    ),
  );
}
