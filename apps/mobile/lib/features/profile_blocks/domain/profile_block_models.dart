class BlockedProfile {
  const BlockedProfile({
    required this.publicProfileId,
    required this.displayName,
    this.avatarRef,
    this.available = true,
  });

  factory BlockedProfile.fromJson(Map<String, dynamic> json) => BlockedProfile(
    publicProfileId: json['publicProfileId'] as String,
    displayName: json['displayName'] as String,
    avatarRef: json['avatarRef'] as String?,
    available: json['available'] as bool? ?? true,
  );

  final String publicProfileId;
  final String displayName;
  final String? avatarRef;
  final bool available;
}

class BlockedProfilePage {
  const BlockedProfilePage({required this.items, this.nextCursor});

  factory BlockedProfilePage.fromJson(Map<String, dynamic> json) =>
      BlockedProfilePage(
        items: (json['items'] as List<dynamic>)
            .map(
              (item) => BlockedProfile.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
        nextCursor: json['nextCursor'] as String?,
      );

  final List<BlockedProfile> items;
  final String? nextCursor;
}
