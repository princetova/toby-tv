class AdminUsersSummary {
  const AdminUsersSummary({
    required this.registeredAccounts,
    required this.viewingProfiles,
  });

  factory AdminUsersSummary.fromJson(Map<String, dynamic> json) =>
      AdminUsersSummary(
        registeredAccounts: json['registeredAccounts'] as int,
        viewingProfiles: json['viewingProfiles'] as int,
      );

  final int registeredAccounts;
  final int viewingProfiles;
}

class AdminUserProfile {
  const AdminUserProfile({
    required this.id,
    required this.profileName,
    required this.createdAt,
    required this.status,
    this.avatarUrl,
  });

  factory AdminUserProfile.fromJson(Map<String, dynamic> json) =>
      AdminUserProfile(
        id: json['id'] as String,
        profileName: json['profileName'] as String,
        avatarUrl: json['avatarUrl'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        status: json['status'] as String,
      );

  final String id;
  final String profileName;
  final String? avatarUrl;
  final DateTime createdAt;
  final String status;
}

class AdminUsersPage {
  const AdminUsersPage({required this.items, required this.nextCursor});

  factory AdminUsersPage.fromJson(Map<String, dynamic> json) => AdminUsersPage(
    items: (json['items'] as List<dynamic>? ?? const [])
        .map((item) => AdminUserProfile.fromJson(item as Map<String, dynamic>))
        .toList(growable: false),
    nextCursor: json['nextCursor'] as String?,
  );

  final List<AdminUserProfile> items;
  final String? nextCursor;
}
