class PublicProfile {
  const PublicProfile({
    required this.publicProfileId,
    required this.displayName,
    required this.isViewer,
    this.avatarRef,
    this.bio,
  });

  factory PublicProfile.fromJson(Map<String, dynamic> json) => PublicProfile(
    publicProfileId: json['publicProfileId'] as String,
    displayName: json['displayName'] as String,
    avatarRef: json['avatarRef'] as String?,
    bio: json['bio'] as String?,
    isViewer: json['isViewer'] as bool? ?? false,
  );

  final String publicProfileId;
  final String displayName;
  final String? avatarRef;
  final String? bio;
  final bool isViewer;
}
