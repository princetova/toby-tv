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
    this.kind = 'MOVIE',
    required this.title,
    required this.synopsis,
    required this.releaseYear,
    required this.maturityRating,
    required this.runtimeMinutes,
    required this.genres,
    required this.state,
    required this.evidence,
    required this.artwork,
    this.comingSoonEnabled = false,
    this.comingSoonReleaseAt,
    this.comingSoonMessage,
    this.publicationRequirements = const AdminPublicationRequirements(),
  });

  factory AdminTitleDetail.fromJson(Map<String, dynamic> json) =>
      AdminTitleDetail(
        id: json['id'] as String,
        kind: json['kind'] as String,
        title: json['title'] as String,
        synopsis: json['synopsis'] as String,
        releaseYear: json['releaseYear'] as int,
        maturityRating: json['maturityRating'] as String,
        runtimeMinutes: json['runtimeMinutes'] as int?,
        genres: (json['genres'] as List<dynamic>? ?? const []).cast<String>(),
        state: json['publicationState'] as String,
        evidence: (json['rightsEvidence'] as List<dynamic>? ?? const [])
            .map(
              (item) =>
                  AdminRightsEvidence.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        artwork: (json['customArtwork'] as List<dynamic>? ?? const [])
            .map(
              (item) =>
                  AdminCatalogueArtwork.fromJson(item as Map<String, dynamic>),
            )
            .toList(growable: false),
        comingSoonEnabled: json['comingSoonEnabled'] as bool? ?? false,
        comingSoonReleaseAt: json['comingSoonReleaseAt'] == null
            ? null
            : DateTime.parse(json['comingSoonReleaseAt'] as String),
        comingSoonMessage: json['comingSoonMessage'] as String?,
        publicationRequirements: AdminPublicationRequirements.fromJson(
          json['publicationRequirements'] as Map<String, dynamic>?,
        ),
      );

  final String id;
  final String kind;
  final String title;
  final String synopsis;
  final int releaseYear;
  final String maturityRating;
  final int? runtimeMinutes;
  final List<String> genres;
  final String state;
  final List<AdminRightsEvidence> evidence;
  final List<AdminCatalogueArtwork> artwork;
  final bool comingSoonEnabled;
  final DateTime? comingSoonReleaseAt;
  final String? comingSoonMessage;
  final AdminPublicationRequirements publicationRequirements;

  AdminCatalogueArtwork? artworkFor(AdminArtworkType type) {
    for (final item in artwork) {
      if (item.type == type) return item;
    }
    return null;
  }
}

class AdminPublicationRequirements {
  const AdminPublicationRequirements({
    this.metadataComplete = false,
    this.availabilityValid = false,
    this.approvedRights = false,
    this.mediaReady = false,
    this.approved = false,
    this.blockers = const [],
  });

  factory AdminPublicationRequirements.fromJson(Map<String, dynamic>? json) =>
      AdminPublicationRequirements(
        metadataComplete: json?['metadataComplete'] as bool? ?? false,
        availabilityValid: json?['availabilityValid'] as bool? ?? false,
        approvedRights: json?['approvedRights'] as bool? ?? false,
        mediaReady: json?['mediaReady'] as bool? ?? false,
        approved: json?['approved'] as bool? ?? false,
        blockers: (json?['blockers'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList(growable: false),
      );

  final bool metadataComplete;
  final bool availabilityValid;
  final bool approvedRights;
  final bool mediaReady;
  final bool approved;
  final List<String> blockers;

  bool get canPublish =>
      metadataComplete &&
      availabilityValid &&
      approvedRights &&
      mediaReady &&
      approved;
}

class AdminSeason {
  const AdminSeason({
    required this.id,
    required this.seriesId,
    required this.seasonNumber,
    required this.title,
    required this.state,
    required this.episodes,
    this.synopsis,
    this.availableFrom,
    this.availableUntil,
  });

  factory AdminSeason.fromJson(Map<String, dynamic> json) => AdminSeason(
    id: json['id'] as String,
    seriesId: json['seriesId'] as String,
    seasonNumber: json['seasonNumber'] as int,
    title: json['title'] as String,
    state: json['publicationState'] as String,
    synopsis: json['synopsis'] as String?,
    availableFrom: json['availableFrom'] == null
        ? null
        : DateTime.parse(json['availableFrom'] as String),
    availableUntil: json['availableUntil'] == null
        ? null
        : DateTime.parse(json['availableUntil'] as String),
    episodes: (json['episodes'] as List<dynamic>? ?? const [])
        .map((item) => AdminEpisode.fromJson(item as Map<String, dynamic>))
        .toList(growable: false),
  );

  final String id;
  final String seriesId;
  final int seasonNumber;
  final String title;
  final String state;
  final List<AdminEpisode> episodes;
  final String? synopsis;
  final DateTime? availableFrom;
  final DateTime? availableUntil;
}

class AdminEpisode {
  const AdminEpisode({
    required this.id,
    required this.seasonId,
    required this.episodeNumber,
    required this.title,
    required this.synopsis,
    required this.runtimeMinutes,
    required this.state,
    required this.playbackReady,
    this.availableFrom,
    this.availableUntil,
  });

  factory AdminEpisode.fromJson(Map<String, dynamic> json) => AdminEpisode(
    id: json['id'] as String,
    seasonId: json['seasonId'] as String,
    episodeNumber: json['episodeNumber'] as int,
    title: json['title'] as String,
    synopsis: json['synopsis'] as String,
    runtimeMinutes: json['runtimeMinutes'] as int,
    state: json['publicationState'] as String,
    availableFrom: json['availableFrom'] == null
        ? null
        : DateTime.parse(json['availableFrom'] as String),
    availableUntil: json['availableUntil'] == null
        ? null
        : DateTime.parse(json['availableUntil'] as String),
    playbackReady:
        json['playbackProvider'] == 'MUX' &&
        json['protectedPlaybackRef'] != null,
  );

  final String id;
  final String seasonId;
  final int episodeNumber;
  final String title;
  final String synopsis;
  final int runtimeMinutes;
  final String state;
  final bool playbackReady;
  final DateTime? availableFrom;
  final DateTime? availableUntil;
}

enum AdminArtworkType {
  poster,
  backdrop;

  String get apiValue => name.toUpperCase();
  String get label => this == poster ? 'Poster' : 'Backdrop';
  double get aspectRatio => this == poster ? 2 / 3 : 16 / 9;
}

class AdminCatalogueArtwork {
  const AdminCatalogueArtwork({
    required this.id,
    required this.type,
    required this.publicRef,
    required this.mimeType,
    required this.width,
    required this.height,
    required this.fileSizeBytes,
    required this.version,
    required this.uploadedAt,
  });

  factory AdminCatalogueArtwork.fromJson(Map<String, dynamic> json) =>
      AdminCatalogueArtwork(
        id: json['id'] as String,
        type: (json['type'] as String) == 'BACKDROP'
            ? AdminArtworkType.backdrop
            : AdminArtworkType.poster,
        publicRef: json['publicRef'] as String,
        mimeType: json['mimeType'] as String,
        width: json['width'] as int,
        height: json['height'] as int,
        fileSizeBytes: json['fileSizeBytes'] as int,
        version: json['version'] as int,
        uploadedAt: DateTime.parse(json['uploadedAt'] as String),
      );

  final String id;
  final AdminArtworkType type;
  final String publicRef;
  final String mimeType;
  final int width;
  final int height;
  final int fileSizeBytes;
  final int version;
  final DateTime uploadedAt;
}

class AdminArtworkUploadSession {
  const AdminArtworkUploadSession({
    required this.storageKey,
    required this.uploadUrl,
    required this.expiresAt,
    required this.requiredHeaders,
  });

  factory AdminArtworkUploadSession.fromJson(Map<String, dynamic> json) =>
      AdminArtworkUploadSession(
        storageKey: json['storageKey'] as String,
        uploadUrl: Uri.parse(json['uploadUrl'] as String),
        expiresAt: DateTime.parse(json['expiresAt'] as String),
        requiredHeaders: (json['requiredHeaders'] as Map<String, dynamic>).map(
          (key, value) => MapEntry(key, value as String),
        ),
      );

  final String storageKey;
  final Uri uploadUrl;
  final DateTime expiresAt;
  final Map<String, String> requiredHeaders;
}

enum AdminCaptionStatus { uploading, preparing, ready, errored }

enum AdminCaptionLanguage {
  english('en', 'English'),
  french('fr', 'French'),
  spanish('es', 'Spanish'),
  portuguese('pt', 'Portuguese'),
  arabic('ar', 'Arabic'),
  german('de', 'German');

  const AdminCaptionLanguage(this.code, this.label);
  final String code;
  final String label;
}

class AdminCaptionTrack {
  const AdminCaptionTrack({
    required this.id,
    required this.mediaAssetId,
    required this.languageCode,
    required this.displayLabel,
    required this.status,
    this.replacementStatus,
  });

  factory AdminCaptionTrack.fromJson(Map<String, dynamic> json) =>
      AdminCaptionTrack(
        id: json['id'] as String,
        mediaAssetId: json['mediaAssetId'] as String,
        languageCode: json['languageCode'] as String,
        displayLabel: json['displayLabel'] as String,
        status: switch (json['status']) {
          'UPLOADING' => AdminCaptionStatus.uploading,
          'PREPARING' => AdminCaptionStatus.preparing,
          'READY' => AdminCaptionStatus.ready,
          _ => AdminCaptionStatus.errored,
        },
        replacementStatus: switch (json['replacementStatus']) {
          'UPLOADING' => AdminCaptionStatus.uploading,
          'PREPARING' => AdminCaptionStatus.preparing,
          'READY' => AdminCaptionStatus.ready,
          'ERRORED' => AdminCaptionStatus.errored,
          _ => null,
        },
      );

  final String id;
  final String mediaAssetId;
  final String languageCode;
  final String displayLabel;
  final AdminCaptionStatus status;
  final AdminCaptionStatus? replacementStatus;

  AdminCaptionStatus get displayedStatus => replacementStatus ?? status;
}

class AdminCaptionUploadSession {
  const AdminCaptionUploadSession({
    required this.captionTrack,
    required this.uploadUrl,
    required this.expiresAt,
    required this.requiredHeaders,
  });

  factory AdminCaptionUploadSession.fromJson(Map<String, dynamic> json) =>
      AdminCaptionUploadSession(
        captionTrack: AdminCaptionTrack.fromJson(
          json['captionTrack'] as Map<String, dynamic>,
        ),
        uploadUrl: Uri.parse(json['uploadUrl'] as String),
        expiresAt: DateTime.parse(json['expiresAt'] as String),
        requiredHeaders: (json['requiredHeaders'] as Map<String, dynamic>).map(
          (key, value) => MapEntry(key, value as String),
        ),
      );

  final AdminCaptionTrack captionTrack;
  final Uri uploadUrl;
  final DateTime expiresAt;
  final Map<String, String> requiredHeaders;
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

enum AdminMediaIngestionState {
  created,
  uploading,
  processing,
  ready,
  failed,
  cancelled,
}

AdminMediaIngestionState _ingestionState(String value) => switch (value) {
  'CREATED' => AdminMediaIngestionState.created,
  'UPLOADING' => AdminMediaIngestionState.uploading,
  'PROCESSING' => AdminMediaIngestionState.processing,
  'READY' => AdminMediaIngestionState.ready,
  'FAILED' => AdminMediaIngestionState.failed,
  _ => AdminMediaIngestionState.cancelled,
};

class AdminMediaIngestionJob {
  const AdminMediaIngestionJob({
    required this.id,
    required this.titleId,
    this.episodeId,
    required this.state,
    required this.uploadExpiresAt,
    required this.lastErrorCode,
    required this.lastErrorMessage,
    required this.createdAt,
    required this.updatedAt,
  });

  factory AdminMediaIngestionJob.fromJson(Map<String, dynamic> json) =>
      AdminMediaIngestionJob(
        id: json['id'] as String,
        titleId: json['titleId'] as String,
        episodeId: json['episodeId'] as String?,
        state: _ingestionState(json['state'] as String),
        uploadExpiresAt: json['uploadExpiresAt'] == null
            ? null
            : DateTime.parse(json['uploadExpiresAt'] as String),
        lastErrorCode: json['lastErrorCode'] as String?,
        lastErrorMessage: json['lastErrorMessage'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  final String id;
  final String titleId;
  final String? episodeId;
  final AdminMediaIngestionState state;
  final DateTime? uploadExpiresAt;
  final String? lastErrorCode;
  final String? lastErrorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isTerminal => switch (state) {
    AdminMediaIngestionState.ready ||
    AdminMediaIngestionState.failed ||
    AdminMediaIngestionState.cancelled => true,
    _ => false,
  };
}

class AdminMediaUploadSession {
  const AdminMediaUploadSession({
    required this.ingestionId,
    required this.state,
    required this.uploadId,
    required this.uploadUrl,
    required this.uploadExpiresAt,
  });

  factory AdminMediaUploadSession.fromJson(Map<String, dynamic> json) =>
      AdminMediaUploadSession(
        ingestionId: json['ingestionId'] as String,
        state: _ingestionState(json['state'] as String),
        uploadId: json['uploadId'] as String,
        uploadUrl: Uri.parse(json['uploadUrl'] as String),
        uploadExpiresAt: DateTime.parse(json['uploadExpiresAt'] as String),
      );

  final String ingestionId;
  final AdminMediaIngestionState state;
  final String uploadId;
  final Uri uploadUrl;
  final DateTime uploadExpiresAt;
}
