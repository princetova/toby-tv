import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../design_system/components/surfaces/toby_presentation.dart';
import '../../../design_system/tokens/app_spacing.dart';
import '../../auth/domain/auth_models.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../application/admin_users_controller.dart';
import '../domain/admin_users_models.dart';

class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  AdminUsersSummary? _summary;
  final _profiles = <AdminUserProfile>[];
  String? _nextCursor;
  Object? _initialError;
  Object? _paginationError;
  bool _loadingInitial = true;
  bool _loadingMore = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    unawaited(_loadInitial());
  }

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _search.dispose();
    _scroll
      ..removeListener(_maybeLoadMore)
      ..dispose();
    super.dispose();
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) unawaited(_loadInitial(refreshSummary: false));
    });
  }

  Future<void> _loadInitial({bool refreshSummary = true}) async {
    final generation = ++_generation;
    setState(() {
      _loadingInitial = true;
      _loadingMore = false;
      _initialError = null;
      _paginationError = null;
      _nextCursor = null;
      _profiles.clear();
    });
    final repository = ref.read(adminUsersRepositoryProvider);
    try {
      final summary = refreshSummary || _summary == null
          ? await repository.summary()
          : _summary!;
      final page = await repository.users(query: _search.text.trim());
      if (!mounted || generation != _generation) return;
      setState(() {
        _summary = summary;
        _profiles.addAll(page.items);
        _nextCursor = page.nextCursor;
        _loadingInitial = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _initialError = error;
        _loadingInitial = false;
      });
    }
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients ||
        _scroll.position.extentAfter > 320 ||
        _nextCursor == null ||
        _loadingInitial ||
        _loadingMore ||
        _paginationError != null) {
      return;
    }
    unawaited(_loadMore());
  }

  Future<void> _loadMore() async {
    final cursor = _nextCursor;
    if (cursor == null || _loadingMore) return;
    final generation = _generation;
    setState(() {
      _loadingMore = true;
      _paginationError = null;
    });
    try {
      final page = await ref
          .read(adminUsersRepositoryProvider)
          .users(query: _search.text.trim(), cursor: cursor);
      if (!mounted || generation != _generation || cursor != _nextCursor) {
        return;
      }
      setState(() {
        final known = _profiles.map((item) => item.id).toSet();
        _profiles.addAll(page.items.where((item) => known.add(item.id)));
        _nextCursor = page.nextCursor;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _paginationError = error;
        _loadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => TobyPresentation(
    builder: (context) => Scaffold(
      key: const ValueKey('admin-users-screen'),
      backgroundColor: context.tobyColors.pageBackground,
      appBar: AppBar(
        title: const Text(
          'Users & audience',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh audience',
            onPressed: _loadingInitial ? null : _loadInitial,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _loadingInitial && _summary == null
            ? const Center(child: CircularProgressIndicator())
            : _initialError != null && _summary == null
            ? _InitialError(error: _initialError!, onRetry: _loadInitial)
            : RefreshIndicator(
                onRefresh: _loadInitial,
                child: CustomScrollView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.large,
                        AppSpacing.large,
                        AppSpacing.large,
                        AppSpacing.medium,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Audience overview',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: AppSpacing.small),
                            Text(
                              'Privacy-conscious account and viewing-profile operations.',
                              style: TextStyle(
                                color: context.tobyColors.secondaryText,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.large),
                            _AudienceSummary(summary: _summary!),
                            const SizedBox(height: AppSpacing.large),
                            TextField(
                              key: const ValueKey('admin-users-search'),
                              controller: _search,
                              onChanged: _searchChanged,
                              textInputAction: TextInputAction.search,
                              decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search_rounded),
                                hintText: 'Search profile names',
                              ),
                            ),
                            const SizedBox(height: AppSpacing.large),
                            Text(
                              'Viewing profiles',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_loadingInitial)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_initialError != null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _InitialError(
                          error: _initialError!,
                          onRetry: () => _loadInitial(refreshSummary: false),
                        ),
                      )
                    else if (_profiles.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyProfiles(
                          hasQuery: _search.text.isNotEmpty,
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.large,
                        ),
                        sliver: SliverList.builder(
                          itemCount: _profiles.length,
                          itemBuilder: (context, index) => _ProfileRow(
                            key: ValueKey(
                              'admin-user-profile-${_profiles[index].id}',
                            ),
                            profile: _profiles[index],
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: _PaginationFooter(
                        loading: _loadingMore,
                        error: _paginationError,
                        hasMore: _nextCursor != null,
                        onRetry: _loadMore,
                      ),
                    ),
                    const SliverToBoxAdapter(
                      child: SizedBox(height: AppSpacing.extraLarge),
                    ),
                  ],
                ),
              ),
      ),
    ),
  );
}

class _AudienceSummary extends StatelessWidget {
  const _AudienceSummary({required this.summary});
  final AdminUsersSummary summary;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.medium,
    runSpacing: AppSpacing.medium,
    children: [
      _MetricCard(
        label: 'Registered accounts',
        value: summary.registeredAccounts,
        icon: Icons.person_outline_rounded,
      ),
      _MetricCard(
        label: 'Viewing profiles',
        value: summary.viewingProfiles,
        icon: Icons.badge_outlined,
      ),
    ],
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: $value',
    excludeSemantics: true,
    child: Container(
      width: 210,
      padding: const EdgeInsets.all(AppSpacing.medium),
      decoration: BoxDecoration(
        color: context.tobyColors.layeredSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.tobyColors.subtleBorder),
      ),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: AppSpacing.small),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$value',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  label,
                  style: TextStyle(color: context.tobyColors.secondaryText),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.profile, super.key});
  final AdminUserProfile profile;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: AppSpacing.small),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.medium,
        vertical: AppSpacing.small,
      ),
      leading: ProfileAvatar(
        name: profile.profileName,
        avatarRef: profile.avatarUrl,
        identityKey: profile.id,
        size: 48,
        shadowBlurRadius: 0,
      ),
      title: Text(
        profile.profileName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text('Joined ${_joinedDate(profile.createdAt)}'),
      trailing: _StatusChip(status: profile.status),
    ),
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      'ACTIVE' => 'Active',
      'PENDING_VERIFICATION' => 'Pending',
      'DISABLED' => 'Disabled',
      'DELETION_PENDING' => 'Deletion pending',
      _ => 'Unavailable',
    };
    return Chip(
      visualDensity: VisualDensity.compact,
      label: Text(label),
      side: BorderSide(color: context.tobyColors.subtleBorder),
    );
  }
}

class _InitialError extends StatelessWidget {
  const _InitialError({required this.error, required this.onRetry});
  final Object error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.people_outline_rounded, size: 42),
          const SizedBox(height: AppSpacing.medium),
          Text(
            _safeError(error),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.tobyColors.secondaryText),
          ),
          const SizedBox(height: AppSpacing.medium),
          OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

class _EmptyProfiles extends StatelessWidget {
  const _EmptyProfiles({required this.hasQuery});
  final bool hasQuery;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.large),
      child: Text(
        hasQuery
            ? 'No viewing profiles match that name.'
            : 'No viewing profiles have been created yet.',
        textAlign: TextAlign.center,
        style: TextStyle(color: context.tobyColors.secondaryText),
      ),
    ),
  );
}

class _PaginationFooter extends StatelessWidget {
  const _PaginationFooter({
    required this.loading,
    required this.error,
    required this.hasMore,
    required this.onRetry,
  });
  final bool loading;
  final Object? error;
  final bool hasMore;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.large),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Center(
          child: TextButton(
            onPressed: onRetry,
            child: const Text('Could not load more. Retry'),
          ),
        ),
      );
    }
    return SizedBox(height: hasMore ? AppSpacing.medium : 0);
  }
}

String _safeError(Object error) {
  if (error is AuthApiException) {
    if (error.statusCode == 401 || error.code == 'UNAUTHORIZED') {
      return 'Your session expired. Sign in again to continue.';
    }
    if (error.statusCode == 403 || error.code == 'FORBIDDEN') {
      return 'You do not have permission to view audience information.';
    }
  }
  return 'Audience information is unavailable right now.';
}

String _joinedDate(DateTime value) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final local = value.toLocal();
  return '${months[local.month - 1]} ${local.day}, ${local.year}';
}
