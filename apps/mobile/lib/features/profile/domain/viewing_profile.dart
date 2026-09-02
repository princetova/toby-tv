class ViewingProfile {
  const ViewingProfile({
    required this.id,
    required this.name,
    this.publicProfileId,
    this.avatarKey,
    this.bio,
  });

  factory ViewingProfile.fromJson(Map<String, dynamic> json) {
    return ViewingProfile(
      id: json['id'] as String,
      publicProfileId: json['publicProfileId'] as String?,
      name: json['name'] as String,
      avatarKey: json['avatarKey'] as String?,
      bio: json['bio'] as String?,
    );
  }

  final String id;
  final String? publicProfileId;
  final String name;
  final String? avatarKey;
  final String? bio;
}
