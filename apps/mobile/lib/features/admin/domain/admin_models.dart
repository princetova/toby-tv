enum AdminRole { superAdmin, contentAdmin, rightsReviewer }

AdminRole _role(String value) => switch (value) {
  'SUPER_ADMIN' => AdminRole.superAdmin,
  'CONTENT_ADMIN' => AdminRole.contentAdmin,
  _ => AdminRole.rightsReviewer,
};

class AdminDashboard {
  const AdminDashboard({required this.role, required this.counts});

  factory AdminDashboard.fromJson(Map<String, dynamic> json) {
    final administrator = json['administrator'] as Map<String, dynamic>;
    final raw = json['counts'] as Map<String, dynamic>;
    return AdminDashboard(
      role: _role(administrator['role'] as String),
      counts: AdminCounts(
        total: raw['total'] as int,
        drafts: raw['drafts'] as int,
        inReview: raw['inReview'] as int,
        published: raw['published'] as int,
        expiringRights: raw['expiringRights'] as int,
      ),
    );
  }

  final AdminRole role;
  final AdminCounts counts;
}

class AdminCounts {
  const AdminCounts({
    required this.total,
    required this.drafts,
    required this.inReview,
    required this.published,
    required this.expiringRights,
  });
  final int total;
  final int drafts;
  final int inReview;
  final int published;
  final int expiringRights;
}

class AdminCatalogueItem {
  const AdminCatalogueItem({
    required this.id,
    required this.title,
    required this.kind,
    required this.releaseYear,
    required this.state,
    required this.rightsStatus,
  });

  factory AdminCatalogueItem.fromJson(Map<String, dynamic> json) {
    final evidence = json['rightsEvidence'] as List<dynamic>? ?? const [];
    return AdminCatalogueItem(
      id: json['id'] as String,
      title: json['title'] as String,
      kind: json['kind'] as String,
      releaseYear: json['releaseYear'] as int,
      state: json['publicationState'] as String,
      rightsStatus: evidence.isEmpty
          ? 'MISSING'
          : (evidence.first as Map<String, dynamic>)['reviewStatus'] as String,
    );
  }

  final String id;
  final String title;
  final String kind;
  final int releaseYear;
  final String state;
  final String rightsStatus;
}

class AdminRightsEvidence {
  const AdminRightsEvidence({
    required this.id,
    required this.licensor,
    required this.licenceType,
    required this.territories,
    required this.validFrom,
    required this.validUntil,
    required this.evidenceRef,
    required this.notes,
    required this.status,
  });

  factory AdminRightsEvidence.fromJson(Map<String, dynamic> json) =>
      AdminRightsEvidence(
        id: json['id'] as String,
        licensor: json['licensor'] as String,
        licenceType: json['licenceType'] as String,
        territories: (json['permittedTerritories'] as List<dynamic>)
            .cast<String>(),
        validFrom: DateTime.parse(json['validFrom'] as String),
        validUntil: json['validUntil'] == null
            ? null
            : DateTime.parse(json['validUntil'] as String),
        evidenceRef: json['evidenceRef'] as String,
        notes: json['notes'] as String?,
        status: json['reviewStatus'] as String,
      );

  final String id;
  final String licensor;
  final String licenceType;
  final List<String> territories;
  final DateTime validFrom;
  final DateTime? validUntil;
  final String evidenceRef;
  final String? notes;
  final String status;
}

class AdminTitleDetail {
  const AdminTitleDetail({
    required this.id,
    required this.title,
    required this.synopsis,
    required this.releaseYear,
    required this.maturityRating,
    required this.runtimeMinutes,
    required this.state,
    required this.evidence,
  });

  factory AdminTitleDetail.fromJson(Map<String, dynamic> json) =>
      AdminTitleDetail(
        id: json['id'] as String,
        title: json['title'] as String,
        synopsis: json['synopsis'] as String,
        releaseYear: json['releaseYear'] as int,
        maturityRating: json['maturityRating'] as String,
        runtimeMinutes: json['runtimeMinutes'] as int?,
        state: json['publicationState'] as String,
        evidence: (json['rightsEvidence'] as List<dynamic>? ?? const [])
            .map(
              (item) =>
                  AdminRightsEvidence.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
      );

  final String id;
  final String title;
  final String synopsis;
  final int releaseYear;
  final String maturityRating;
  final int? runtimeMinutes;
  final String state;
  final List<AdminRightsEvidence> evidence;
}

class AdminAuditEvent {
  const AdminAuditEvent({
    required this.id,
    required this.action,
    required this.createdAt,
    required this.actorName,
  });

  factory AdminAuditEvent.fromJson(Map<String, dynamic> json) {
    final actor = json['actor'] as Map<String, dynamic>;
    final user = actor['user'] as Map<String, dynamic>;
    return AdminAuditEvent(
      id: json['id'] as String,
      action: json['action'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      actorName: user['displayName'] as String,
    );
  }
  final String id;
  final String action;
  final DateTime createdAt;
  final String actorName;
}
