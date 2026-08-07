class ViewingProfile {
  const ViewingProfile({required this.id, required this.name, this.avatarKey});

  factory ViewingProfile.fromJson(Map<String, dynamic> json) {
    return ViewingProfile(
      id: json['id'] as String,
      name: json['name'] as String,
      avatarKey: json['avatarKey'] as String?,
    );
  }

  final String id;
  final String name;
  final String? avatarKey;
}
