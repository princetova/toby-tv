import '../../catalogue/domain/catalogue_models.dart';

class MoodVibe {
  const MoodVibe({
    required this.id,
    required this.emoji,
    required this.label,
    required this.description,
    required this.enabled,
    required this.displayOrder,
  });

  factory MoodVibe.fromJson(Map<String, dynamic> json) => MoodVibe(
    id: json['id'] as String,
    emoji: json['emoji'] as String,
    label: json['label'] as String,
    description: json['description'] as String?,
    enabled: json['enabled'] as bool? ?? true,
    displayOrder: json['displayOrder'] as int,
  );

  final String id;
  final String emoji;
  final String label;
  final String? description;
  final bool enabled;
  final int displayOrder;
}

class MoodVibeTitlePage {
  const MoodVibeTitlePage({
    required this.vibe,
    required this.items,
    this.nextCursor,
  });

  factory MoodVibeTitlePage.fromJson(Map<String, dynamic> json) =>
      MoodVibeTitlePage(
        vibe: MoodVibe.fromJson(json['vibe'] as Map<String, dynamic>),
        items: (json['items'] as List<dynamic>? ?? const [])
            .map(
              (item) => CatalogueTitle.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
        nextCursor: json['nextCursor'] as String?,
      );

  final MoodVibe vibe;
  final List<CatalogueTitle> items;
  final String? nextCursor;
}

class AdminTitleMoodVibes {
  const AdminTitleMoodVibes({
    required this.titleId,
    required this.vocabulary,
    required this.selectedVibeIds,
  });

  factory AdminTitleMoodVibes.fromJson(Map<String, dynamic> json) =>
      AdminTitleMoodVibes(
        titleId: json['titleId'] as String,
        vocabulary: (json['vocabulary'] as List<dynamic>? ?? const [])
            .map((item) => MoodVibe.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
        selectedVibeIds: (json['selectedVibeIds'] as List<dynamic>? ?? const [])
            .cast<String>()
            .toSet(),
      );

  final String titleId;
  final List<MoodVibe> vocabulary;
  final Set<String> selectedVibeIds;
}
