enum ReportFilter {
  pending('PENDING', 'Pending'),
  reviewed('REVIEWED', 'Reviewed'),
  dismissed('DISMISSED', 'Dismissed');

  const ReportFilter(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

enum ReportAction { dismiss, hide, restore }

class AdminCommentReport {
  const AdminCommentReport({
    required this.commentId,
    required this.body,
    required this.moderationState,
    required this.isReply,
    this.parentBody,
    required this.title,
    required this.authorName,
    this.avatarRef,
    required this.reportCount,
    required this.reasons,
    required this.latestReportedAt,
  });
  final String commentId, body, moderationState, title, authorName;
  final String? parentBody, avatarRef;
  final bool isReply;
  final int reportCount;
  final List<String> reasons;
  final DateTime latestReportedAt;

  factory AdminCommentReport.fromJson(Map<String, dynamic> json) {
    final author = json['author'] as Map<String, dynamic>;
    return AdminCommentReport(
      commentId: json['commentId'] as String,
      body: json['body'] as String,
      moderationState: json['moderationState'] as String,
      isReply: json['isReply'] as bool,
      parentBody: json['parentBody'] as String?,
      title: json['title'] as String,
      authorName: author['displayName'] as String,
      avatarRef: author['avatarRef'] as String?,
      reportCount: json['reportCount'] as int,
      reasons: (json['reasons'] as List).cast<String>(),
      latestReportedAt: DateTime.parse(json['latestReportedAt'] as String),
    );
  }
  AdminCommentReport withModeration(String value) => AdminCommentReport(
    commentId: commentId,
    body: body,
    moderationState: value,
    isReply: isReply,
    parentBody: parentBody,
    title: title,
    authorName: authorName,
    avatarRef: avatarRef,
    reportCount: reportCount,
    reasons: reasons,
    latestReportedAt: latestReportedAt,
  );
}

class AdminReportPage {
  const AdminReportPage({
    required this.items,
    this.nextCursor,
    required this.pendingCount,
    this.pendingCountCapped = false,
  });
  final List<AdminCommentReport> items;
  final String? nextCursor;
  final int pendingCount;
  final bool pendingCountCapped;
  factory AdminReportPage.fromJson(Map<String, dynamic> json) =>
      AdminReportPage(
        items: (json['items'] as List)
            .map(
              (item) =>
                  AdminCommentReport.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        nextCursor: json['nextCursor'] as String?,
        pendingCount: json['pendingCount'] as int,
        pendingCountCapped: json['pendingCountCapped'] as bool,
      );
}

class ReportActionResult {
  const ReportActionResult({
    required this.commentId,
    required this.moderationState,
    required this.pendingCount,
    this.pendingCountCapped = false,
  });
  final String commentId, moderationState;
  final int pendingCount;
  final bool pendingCountCapped;
  factory ReportActionResult.fromJson(Map<String, dynamic> json) =>
      ReportActionResult(
        commentId: json['commentId'] as String,
        moderationState: json['moderationState'] as String,
        pendingCount: json['pendingCount'] as int,
        pendingCountCapped: json['pendingCountCapped'] as bool,
      );
}

String reportReasonLabel(String reason) => switch (reason) {
  'SPAM' => 'Spam',
  'HARASSMENT' => 'Harassment',
  'HATE_ABUSE' => 'Hate / abuse',
  'SEXUAL_INAPPROPRIATE' => 'Sexual / inappropriate content',
  _ => 'Other',
};
