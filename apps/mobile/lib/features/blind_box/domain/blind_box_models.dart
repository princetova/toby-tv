import '../../catalogue/domain/catalogue_models.dart';

enum BlindBoxMood {
  chill('CHILL', '😌', 'Chill'),
  funny('FUNNY', '😂', 'Funny'),
  scary('SCARY', '😱', 'Scary'),
  mindBending('MIND_BENDING', '🤯', 'Mind-bending'),
  romantic('ROMANTIC', '❤️', 'Romantic'),
  intense('INTENSE', '🔥', 'Intense'),
  surprise('SURPRISE', '🎲', 'Surprise me');

  const BlindBoxMood(this.apiValue, this.emoji, this.label);

  final String apiValue;
  final String emoji;
  final String label;
}

class BlindBoxPick {
  const BlindBoxPick({required this.mood, this.item});

  factory BlindBoxPick.fromJson(Map<String, dynamic> json) => BlindBoxPick(
    mood: BlindBoxMood.values.firstWhere(
      (value) => value.apiValue == json['mood'],
    ),
    item: json['item'] is Map<String, dynamic>
        ? CatalogueTitle.fromJson(json['item'] as Map<String, dynamic>)
        : null,
  );

  final BlindBoxMood mood;
  final CatalogueTitle? item;
}
