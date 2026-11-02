import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../profile/presentation/widgets/profile_avatar.dart';
import '../application/comment_reports_controller.dart';
import '../domain/comment_report_models.dart';

class CommentReportsScreen extends ConsumerWidget {
  const CommentReportsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(commentReportsProvider);
    final controller = ref.read(commentReportsProvider.notifier);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comment Reports'),
        actions: [
          IconButton(
            tooltip: 'Refresh reports',
            onPressed: state.busy.isEmpty && !state.forbidden
                ? () => controller.refresh()
                : null,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: state.forbidden
          ? const Center(child: Text('You do not have access to reports.'))
          : SafeArea(
              child: ListView(
                key: const PageStorageKey('admin-comment-reports'),
                padding: const EdgeInsets.all(16),
                children: [
                  if (state.pendingCount != null)
                    Text(
                      'Pending reports: ${state.pendingCount}${state.pendingCountCapped ? '+' : ''}',
                      key: const ValueKey('pending-reports-count'),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final filter in ReportFilter.values)
                        ChoiceChip(
                          label: Text(filter.label),
                          selected: state.filter == filter,
                          onSelected: state.busy.isEmpty
                              ? (_) => controller.refresh(filter)
                              : null,
                        ),
                    ],
                  ),
                  if (state.refreshing && state.loaded)
                    const LinearProgressIndicator(),
                  if (state.error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        children: [
                          Text(state.error!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: () => controller.refresh(),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  if (!state.loaded && state.error == null)
                    const Padding(
                      padding: EdgeInsets.all(48),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (state.loaded && state.items.isEmpty && !state.refreshing)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'No ${state.filter.label.toLowerCase()} reports.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final report in state.items)
                    Card(
                      key: ValueKey('report-${report.commentId}'),
                      child: ExpansionTile(
                        key: PageStorageKey(
                          'report-context-${report.commentId}',
                        ),
                        leading: ProfileAvatar(
                          name: report.authorName,
                          avatarRef: report.avatarRef,
                          identityKey: report.commentId,
                          size: 40,
                          showBorder: false,
                        ),
                        title: Text(report.title),
                        subtitle: Text(
                          '${report.authorName} • ${report.isReply ? 'Reply' : 'Comment'}\n'
                          '${report.reportCount} ${state.filter.label.toLowerCase()} report(s) • ${report.moderationState.toLowerCase()}',
                        ),
                        childrenPadding: const EdgeInsets.all(16),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            report.reasons.map(reportReasonLabel).join(', '),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Latest report: ${report.latestReportedAt.toLocal()}',
                          ),
                          const SizedBox(height: 12),
                          SelectableText(
                            report.body,
                            key: PageStorageKey(
                              'report-body-${report.commentId}',
                            ),
                          ),
                          if (report.parentBody != null) ...[
                            const SizedBox(height: 12),
                            const Text('Parent comment'),
                            SelectableText(
                              report.parentBody!,
                              key: PageStorageKey(
                                'report-parent-${report.commentId}',
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (state.busy.contains(report.commentId))
                            const LinearProgressIndicator(),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (state.filter == ReportFilter.pending)
                                OutlinedButton(
                                  onPressed: state.busy.isEmpty
                                      ? () => _confirm(
                                          context,
                                          ref,
                                          report,
                                          ReportAction.dismiss,
                                        )
                                      : null,
                                  child: const Text('Dismiss reports'),
                                ),
                              if (report.moderationState == 'VISIBLE' ||
                                  state.filter == ReportFilter.pending)
                                FilledButton(
                                  onPressed: state.busy.isEmpty
                                      ? () => _confirm(
                                          context,
                                          ref,
                                          report,
                                          ReportAction.hide,
                                        )
                                      : null,
                                  child: Text(
                                    report.moderationState == 'VISIBLE'
                                        ? 'Hide comment'
                                        : 'Resolve reports',
                                  ),
                                ),
                              if (report.moderationState == 'MODERATED')
                                OutlinedButton(
                                  onPressed: state.busy.isEmpty
                                      ? () => _confirm(
                                          context,
                                          ref,
                                          report,
                                          ReportAction.restore,
                                        )
                                      : null,
                                  child: const Text('Restore comment'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  if (state.nextCursor != null)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: OutlinedButton(
                        onPressed:
                            state.loadingMore ||
                                state.refreshing ||
                                state.busy.isNotEmpty
                            ? null
                            : controller.loadMore,
                        child: Text(
                          state.loadingMore ? 'Loading more…' : 'Load more',
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref,
    AdminCommentReport report,
    ReportAction action,
  ) async {
    final controller = ref.read(commentReportsProvider.notifier);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(switch (action) {
          ReportAction.dismiss => 'Dismiss pending reports?',
          ReportAction.hide => 'Hide comment and resolve reports?',
          ReportAction.restore => 'Restore comment visibility?',
        }),
        content: const Text(
          'This moderation action will be recorded in the admin audit.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await controller.act(report.commentId, action);
    }
  }
}
