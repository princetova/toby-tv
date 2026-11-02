class UpcomingTitle {
  const UpcomingTitle({
    required this.id,
    required this.kind,
    required this.title,
    required this.slug,
    required this.releaseAt,
    required this.releaseMessage,
    required this.summary,
    required this.artworkRef,
    required this.artworkExpiresAt,
    required this.reminded,
  });

  factory UpcomingTitle.fromJson(Map<String, dynamic> json) => UpcomingTitle(
    id: json['id'] as String,
    kind: json['kind'] as String,
    title: json['title'] as String,
    slug: json['slug'] as String,
    releaseAt: json['releaseAt'] == null
        ? null
        : DateTime.parse(json['releaseAt'] as String),
    releaseMessage: json['releaseMessage'] as String?,
    summary: json['synopsis'] as String,
    artworkRef: json['artworkRef'] as String?,
    artworkExpiresAt: json['artworkExpiresAt'] == null
        ? null
        : DateTime.parse(json['artworkExpiresAt'] as String),
    reminded: json['reminded'] as bool? ?? false,
  );

  final String id;
  final String kind;
  final String title;
  final String slug;
  final DateTime? releaseAt;
  final String? releaseMessage;
  final String summary;
  final String? artworkRef;
  final DateTime? artworkExpiresAt;
  final bool reminded;

  String get releaseLabel {
    if (releaseMessage != null && releaseMessage!.isNotEmpty) {
      return releaseMessage!;
    }
    final date = releaseAt;
    if (date == null) return 'Date to be announced';
    return 'Coming ${_monthName(date.month)} ${date.day}, ${date.year}';
  }
}

String _monthName(int month) => const [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
][month - 1];
