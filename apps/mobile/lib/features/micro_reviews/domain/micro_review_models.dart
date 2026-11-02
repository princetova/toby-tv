class MicroReviewTag {
  const MicroReviewTag({
    required this.id,
    required this.emoji,
    required this.label,
    required this.enabled,
    required this.displayOrder,
  });

  factory MicroReviewTag.fromJson(Map<String, dynamic> json) => MicroReviewTag(
    id: json['id'] as String,
    emoji: json['emoji'] as String,
    label: json['label'] as String,
    enabled: json['enabled'] as bool? ?? true,
    displayOrder: json['displayOrder'] as int? ?? 0,
  );

  final String id;
  final String emoji;
  final String label;
  final bool enabled;
  final int displayOrder;
}

class MicroReviewAggregate extends MicroReviewTag {
  const MicroReviewAggregate({
    required super.id,
    required super.emoji,
    required super.label,
    required super.enabled,
    required super.displayOrder,
    required this.voteCount,
    required this.percentage,
  });

  factory MicroReviewAggregate.fromJson(Map<String, dynamic> json) =>
      MicroReviewAggregate(
        id: json['id'] as String,
        emoji: json['emoji'] as String,
        label: json['label'] as String,
        enabled: json['enabled'] as bool? ?? true,
        displayOrder: json['displayOrder'] as int? ?? 0,
        voteCount: json['voteCount'] as int? ?? 0,
        percentage: json['percentage'] as int?,
      );

  final int voteCount;
  final int? percentage;
}

class MovieMicroReviewSummary {
  const MovieMicroReviewSummary({
    required this.reviewerCount,
    required this.showPercentages,
    required this.eligible,
    required this.activeTags,
    required this.selectedTagIds,
    required this.topTags,
  });

  factory MovieMicroReviewSummary.fromJson(Map<String, dynamic> json) =>
      MovieMicroReviewSummary(
        reviewerCount: json['reviewerCount'] as int? ?? 0,
        showPercentages: json['showPercentages'] as bool? ?? false,
        eligible: json['eligible'] as bool? ?? false,
        activeTags: (json['activeTags'] as List<dynamic>? ?? const [])
            .map(
              (item) => MicroReviewTag.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
        selectedTagIds: (json['selectedTagIds'] as List<dynamic>? ?? const [])
            .cast<String>()
            .toSet(),
        topTags: (json['topTags'] as List<dynamic>? ?? const [])
            .map(
              (item) =>
                  MicroReviewAggregate.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
      );

  final int reviewerCount;
  final bool showPercentages;
  final bool eligible;
  final List<MicroReviewTag> activeTags;
  final Set<String> selectedTagIds;
  final List<MicroReviewAggregate> topTags;
}
