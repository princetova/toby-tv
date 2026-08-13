import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/admin_controller.dart';
import '../domain/admin_models.dart';
import 'admin_media_ingestion_panel.dart';
import 'admin_title_editor_screen.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  final _search = TextEditingController();
  String? _state;
  late Future<List<AdminCatalogueItem>> _catalogue;

  @override
  void initState() {
    super.initState();
    _catalogue = _loadCatalogue();
  }

  Future<List<AdminCatalogueItem>> _loadCatalogue() => ref
      .read(adminRepositoryProvider)
      .catalogue(query: _search.text.trim(), state: _state);

  void _reload() {
    ref.invalidate(adminDashboardProvider);
    setState(() => _catalogue = _loadCatalogue());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(adminDashboardProvider);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text(
          'TOBY TV Admin',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF102A5B), Colors.black, Colors.black],
          ),
        ),
        child: SafeArea(
          top: false,
          child: dashboard.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => _AdminError(onRetry: _reload),
            data: (summary) => RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.large),
                children: [
                  Text(
                    'Content operations',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _roleLabel(summary.role),
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: AppSpacing.large),
                  _SummaryGrid(counts: summary.counts),
                  if (summary.role != AdminRole.rightsReviewer) ...[
                    const SizedBox(height: AppSpacing.extraLarge),
                    const AdminMediaIngestionPanel(),
                  ],
                  const SizedBox(height: AppSpacing.extraLarge),
                  Text(
                    'Catalogue',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  Wrap(
                    spacing: AppSpacing.small,
                    runSpacing: AppSpacing.small,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 360,
                        child: TextField(
                          key: const ValueKey('admin-catalogue-search'),
                          controller: _search,
                          style: const TextStyle(color: Colors.white),
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _reload(),
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Search titles',
                          ),
                        ),
                      ),
                      DropdownButton<String?>(
                        value: _state,
                        dropdownColor: const Color(0xFF202124),
                        hint: const Text('All states'),
                        items: const [
                          DropdownMenuItem(
                            value: null,
                            child: Text('All states'),
                          ),
                          DropdownMenuItem(
                            value: 'DRAFT',
                            child: Text('Draft'),
                          ),
                          DropdownMenuItem(
                            value: 'IN_REVIEW',
                            child: Text('In review'),
                          ),
                          DropdownMenuItem(
                            value: 'APPROVED',
                            child: Text('Approved'),
                          ),
                          DropdownMenuItem(
                            value: 'PUBLISHED',
                            child: Text('Published'),
                          ),
                          DropdownMenuItem(
                            value: 'UNPUBLISHED',
                            child: Text('Unpublished'),
                          ),
                          DropdownMenuItem(
                            value: 'ARCHIVED',
                            child: Text('Archived'),
                          ),
                        ],
                        onChanged: (value) {
                          _state = value;
                          _reload();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  FutureBuilder<List<AdminCatalogueItem>>(
                    future: _catalogue,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.all(48),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.hasError) {
                        return _AdminError(onRetry: _reload);
                      }
                      final items = snapshot.data ?? const [];
                      if (items.isEmpty) return const _AdminEmpty();
                      return LayoutBuilder(
                        builder: (context, constraints) {
                          if (constraints.maxWidth >= 760) {
                            return _CatalogueTable(
                              items: items,
                              role: summary.role,
                              onChanged: _reload,
                            );
                          }
                          return Column(
                            children: items
                                .map(
                                  (item) => _CatalogueCard(
                                    item: item,
                                    role: summary.role,
                                    onChanged: _reload,
                                  ),
                                )
                                .toList(),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _roleLabel(AdminRole role) => switch (role) {
    AdminRole.superAdmin => 'Super administrator',
    AdminRole.contentAdmin => 'Content administrator',
    AdminRole.rightsReviewer => 'Rights reviewer',
  };
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.counts});
  final AdminCounts counts;

  @override
  Widget build(BuildContext context) {
    final cards = [
      ('Total titles', counts.total, Icons.movie_filter_outlined),
      ('Drafts', counts.drafts, Icons.edit_note_rounded),
      ('In review', counts.inReview, Icons.fact_check_outlined),
      ('Published', counts.published, Icons.public_rounded),
      ('Rights expiring', counts.expiringRights, Icons.schedule_rounded),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth >= 900
            ? (constraints.maxWidth - 48) / 5
            : constraints.maxWidth >= 520
            ? (constraints.maxWidth - 12) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards
              .map(
                (card) => Semantics(
                  label: '${card.$1}: ${card.$2}',
                  excludeSemantics: true,
                  child: Container(
                    width: width,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xE6222225),
                      border: Border.all(color: const Color(0xFF3C465B)),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(card.$3, color: AppColors.brandBlue),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${card.$2}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                card.$1,
                                style: const TextStyle(color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _CatalogueCard extends StatelessWidget {
  const _CatalogueCard({
    required this.item,
    required this.role,
    required this.onChanged,
  });
  final AdminCatalogueItem item;
  final AdminRole role;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFF1B1B1E),
    child: ListTile(
      minVerticalPadding: 16,
      title: Text(
        item.title,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        '${item.kind} • ${item.releaseYear}\n${item.state} • Rights ${item.rightsStatus}',
        style: const TextStyle(color: AppColors.muted),
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                AdminTitleEditorScreen(titleId: item.id, role: role),
          ),
        );
        onChanged();
      },
    ),
  );
}

class _CatalogueTable extends StatelessWidget {
  const _CatalogueTable({
    required this.items,
    required this.role,
    required this.onChanged,
  });
  final List<AdminCatalogueItem> items;
  final AdminRole role;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: DataTable(
      columns: const [
        DataColumn(label: Text('Title')),
        DataColumn(label: Text('Type')),
        DataColumn(label: Text('Lifecycle')),
        DataColumn(label: Text('Rights')),
        DataColumn(label: Text('')),
      ],
      rows: items
          .map(
            (item) => DataRow(
              cells: [
                DataCell(Text(item.title)),
                DataCell(Text('${item.kind} • ${item.releaseYear}')),
                DataCell(Text(item.state)),
                DataCell(Text(item.rightsStatus)),
                DataCell(
                  IconButton(
                    tooltip: 'Open ${item.title}',
                    icon: const Icon(Icons.open_in_new_rounded),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AdminTitleEditorScreen(
                            titleId: item.id,
                            role: role,
                          ),
                        ),
                      );
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
          )
          .toList(),
    ),
  );
}

class _AdminEmpty extends StatelessWidget {
  const _AdminEmpty();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(48),
    child: Center(
      child: Column(
        children: [
          Icon(Icons.video_library_outlined, size: 48, color: AppColors.muted),
          SizedBox(height: 12),
          Text(
            'No catalogue titles match these filters.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class _AdminError extends StatelessWidget {
  const _AdminError({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_rounded, size: 48, color: AppColors.muted),
          const SizedBox(height: 12),
          const Text(
            'Admin data could not be loaded.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
