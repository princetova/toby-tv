import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_colors.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../application/admin_controller.dart';
import '../domain/admin_models.dart';
import 'admin_create_title_screen.dart';
import 'admin_media_ingestion_panel.dart';
import 'admin_title_editor_screen.dart';
import 'comment_reports_screen.dart';
import '../../notifications/presentation/announcement_dialog.dart';
import '../../micro_reviews/presentation/admin_micro_review_tags_screen.dart';
import '../../mood_vibes/presentation/admin_mood_vibes_screen.dart';
import 'admin_users_screen.dart';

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
  int _ingestionPanelRevision = 0;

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

  Future<void> _createTitle() async {
    final titleId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const AdminCreateTitleScreen()),
    );
    if (!mounted || titleId == null) return;
    ref.invalidate(adminDashboardProvider);
    setState(() {
      _state = 'DRAFT';
      _catalogue = _loadCatalogue();
      _ingestionPanelRevision += 1;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Draft created. It is now available in Secure media ingestion.',
        ),
      ),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(adminDashboardProvider);
    return TobyPresentation(
      builder: (context) {
        return Scaffold(
          key: const ValueKey('admin-theme-surface'),
          backgroundColor: context.tobyColors.pageBackground,
          appBar: AppBar(
            title: Text(
              MediaQuery.sizeOf(context).width < 600
                  ? 'Admin'
                  : 'TOBY TV Admin',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            actions: [
              IconButton(
                key: const ValueKey('admin-users-entry'),
                tooltip: 'Users and audience',
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(builder: (_) => const AdminUsersScreen()),
                ),
                icon: const Icon(Icons.groups_2_outlined),
              ),
              if (dashboard.asData?.value.role == AdminRole.superAdmin)
                IconButton(
                  key: const ValueKey('admin-publish-announcement'),
                  tooltip: 'Publish announcement',
                  onPressed: () => showAnnouncementDialog(context),
                  icon: const Icon(Icons.campaign_outlined),
                ),
              if (dashboard.asData?.value.role == AdminRole.superAdmin)
                IconButton(
                  key: const ValueKey('admin-community-entry'),
                  tooltip: 'Community micro-review tags',
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const AdminMicroReviewTagsScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.people_alt_outlined),
                ),
              if (dashboard.asData?.value.role == AdminRole.superAdmin)
                IconButton(
                  key: const ValueKey('admin-mood-vibes-entry'),
                  tooltip: 'Catalogue discovery Mood & Vibes',
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const AdminMoodVibesScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.auto_awesome_outlined),
                ),
              if (dashboard.asData?.value.role == AdminRole.superAdmin)
                IconButton(
                  key: const ValueKey('admin-reports-entry'),
                  tooltip: 'Comment reports',
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const CommentReportsScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.flag_outlined),
                ),
              IconButton(
                tooltip: 'Refresh dashboard',
                onPressed: _reload,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.025),
                    context.tobyColors.pageBackground,
                  ),
                  context.tobyColors.pageBackground,
                  context.tobyColors.pageBackground,
                ],
              ),
            ),
            child: SafeArea(
              top: false,
              child: dashboard.when(
                loading: () => const _AdminDashboardLoading(),
                error: (_, _) => _AdminError(onRetry: _reload),
                data: (summary) => RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.large),
                    children: [
                      const TobySectionIntro(
                        eyebrow: 'Studio',
                        title: 'Content operations',
                        description:
                            'Manage the catalogue. Prepare media. Publish with confidence.',
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _roleLabel(summary.role),
                        style: TextStyle(
                          color: context.tobyColors.secondaryText,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.large),
                      _SummaryGrid(counts: summary.counts),
                      if (summary.role != AdminRole.rightsReviewer) ...[
                        const SizedBox(height: AppSpacing.extraLarge),
                        AdminMediaIngestionPanel(
                          key: ValueKey(
                            'admin-media-ingestion-$_ingestionPanelRevision',
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.extraLarge),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.medium,
                        runSpacing: AppSpacing.small,
                        children: [
                          Text(
                            'Catalogue',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: context.tobyColors.primaryText,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          if (summary.role != AdminRole.rightsReviewer)
                            FilledButton.icon(
                              key: const ValueKey('admin-new-title'),
                              onPressed: _createTitle,
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('New title'),
                            ),
                        ],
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
                              style: TextStyle(
                                color: context.tobyColors.primaryText,
                              ),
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
                            dropdownColor: context.tobyColors.layeredSurface,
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
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const _CatalogueLoadingRows();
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
      },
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
        final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.25;
        final width = largeText
            ? constraints.maxWidth
            : constraints.maxWidth >= 900
            ? (constraints.maxWidth - 48) / 5
            : constraints.maxWidth >= 340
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
                      color: context.tobyColors.layeredSurface,
                      borderRadius: BorderRadius.circular(12),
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
                                style: TextStyle(
                                  color: context.tobyColors.primaryText,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                card.$1,
                                style: TextStyle(
                                  color: context.tobyColors.secondaryText,
                                ),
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

class _AdminDashboardLoading extends StatelessWidget {
  const _AdminDashboardLoading();

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.large),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              _AdminLoadingBlock(height: 28, widthFactor: 0.34),
              SizedBox(height: 10),
              _AdminLoadingBlock(height: 16, widthFactor: 0.55),
              SizedBox(height: 28),
              _AdminLoadingBlock(height: 104),
              SizedBox(height: 12),
              _AdminLoadingBlock(height: 104),
            ],
          ),
        ),
      ),
    ),
  );
}

class _CatalogueLoadingRows extends StatelessWidget {
  const _CatalogueLoadingRows();

  @override
  Widget build(BuildContext context) => Column(
    children: const [
      SizedBox(height: 8),
      _AdminLoadingBlock(height: 68),
      SizedBox(height: 8),
      _AdminLoadingBlock(height: 68),
      SizedBox(height: 8),
      _AdminLoadingBlock(height: 68),
    ],
  );
}

class _AdminLoadingBlock extends StatelessWidget {
  const _AdminLoadingBlock({required this.height, this.widthFactor});

  final double height;
  final double? widthFactor;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: widthFactor ?? 1,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: context.tobyColors.layeredSurface,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
  );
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
    color: context.tobyColors.layeredSurface,
    surfaceTintColor: Colors.transparent,
    child: ListTile(
      minVerticalPadding: 16,
      title: Text(
        item.title,
        style: TextStyle(
          color: context.tobyColors.primaryText,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        '${item.kind} • ${item.releaseYear}\n${item.state} • Rights ${item.rightsStatus}',
        style: TextStyle(color: context.tobyColors.secondaryText),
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(48),
    child: Center(
      child: Column(
        children: [
          Icon(
            Icons.video_library_outlined,
            size: 48,
            color: context.tobyColors.secondaryText,
          ),
          const SizedBox(height: 12),
          const Text(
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
          Icon(
            Icons.cloud_off_rounded,
            size: 48,
            color: context.tobyColors.secondaryText,
          ),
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
