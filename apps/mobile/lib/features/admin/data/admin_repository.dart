import '../../auth/data/auth_api_client.dart';
import '../domain/admin_models.dart';

abstract interface class AdminRepository {
  Future<AdminDashboard> dashboard();
  Future<List<AdminCatalogueItem>> catalogue({String? query, String? state});
  Future<String> createTitle(Map<String, dynamic> input);
  Future<AdminTitleDetail> detail(String titleId);
  Future<List<AdminAuditEvent>> audit(String titleId);
  Future<void> updateMetadata(String titleId, Map<String, dynamic> input);
  Future<void> updateComingSoon(String titleId, Map<String, dynamic> input);
  Future<void> createEvidence(String titleId, Map<String, dynamic> input);
  Future<void> updateEvidence(String evidenceId, Map<String, dynamic> input);
  Future<void> action(
    String titleId,
    String action, [
    Map<String, dynamic> input = const {},
  ]);
  Future<AdminMediaUploadSession> createMediaIngestion(String titleId);
  Future<AdminMediaIngestionJob?> currentMediaIngestion(String titleId);
  Future<AdminMediaIngestionJob> mediaIngestion(String ingestionId);
  Future<AdminMediaIngestionJob> markMediaUploading(String ingestionId);
  Future<AdminMediaIngestionJob> reportMediaUploadFailed(String ingestionId);
  Future<AdminMediaIngestionJob> cancelMediaIngestion(String ingestionId);
  Future<AdminMediaUploadSession> retryMediaIngestion(String ingestionId);
  Future<AdminArtworkUploadSession> createArtworkUploadSession(
    String titleId,
    AdminArtworkType type,
    String mimeType,
    int fileSizeBytes,
  );
  Future<AdminCatalogueArtwork> completeArtworkUpload(
    String titleId,
    AdminArtworkType type,
    String storageKey,
  );
  Future<void> removeArtwork(String titleId, AdminArtworkType type);
  Future<List<AdminCaptionTrack>> captions(String titleId);
  Future<AdminCaptionUploadSession> createCaptionUploadSession(
    String titleId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  );
  Future<AdminCaptionTrack> completeCaptionUpload(
    String titleId,
    String captionTrackId,
  );
  Future<AdminCaptionUploadSession> createCaptionReplacementUploadSession(
    String titleId,
    String captionTrackId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  );
  Future<AdminCaptionTrack> completeCaptionReplacement(
    String titleId,
    String captionTrackId,
  );
  Future<void> removeCaption(String titleId, String captionTrackId);
}

abstract interface class AdminSeriesRepository {
  Future<List<AdminSeason>> seasons(String titleId);
  Future<void> createSeason(String titleId, Map<String, dynamic> input);
  Future<void> updateSeason(
    String titleId,
    String seasonId,
    Map<String, dynamic> input,
  );
  Future<AdminEpisode> createEpisode(
    String titleId,
    String seasonId,
    Map<String, dynamic> input,
  );
  Future<void> updateEpisode(
    String titleId,
    String seasonId,
    String episodeId,
    Map<String, dynamic> input,
  );
  Future<void> childAction(String path, String action);
  Future<AdminMediaUploadSession> createEpisodeMediaIngestion(
    String titleId,
    String seasonId,
    String episodeId,
  );
  Future<AdminMediaIngestionJob?> currentEpisodeMediaIngestion(
    String titleId,
    String seasonId,
    String episodeId,
  );
}

abstract interface class AdminEpisodeCaptionRepository {
  Future<List<AdminCaptionTrack>> episodeCaptions(
    String titleId,
    String seasonId,
    String episodeId,
  );
  Future<AdminCaptionUploadSession> createEpisodeCaptionUploadSession(
    String titleId,
    String seasonId,
    String episodeId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  );
  Future<AdminCaptionTrack> completeEpisodeCaptionUpload(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  );
  Future<AdminCaptionUploadSession> createEpisodeCaptionReplacementUploadSession(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  );
  Future<AdminCaptionTrack> completeEpisodeCaptionReplacement(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  );
  Future<void> removeEpisodeCaption(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  );
}

class HttpAdminRepository
    implements AdminRepository, AdminSeriesRepository, AdminEpisodeCaptionRepository {
  const HttpAdminRepository(this._client, this._tokenProvider);
  final AuthApiClient _client;
  final Future<String> Function() _tokenProvider;

  Future<String> _token() => _tokenProvider();

  @override
  Future<AdminDashboard> dashboard() async => AdminDashboard.fromJson(
    await _client.get('admin/dashboard', bearerToken: await _token()),
  );

  @override
  Future<List<AdminCatalogueItem>> catalogue({
    String? query,
    String? state,
  }) async {
    final parameters = <String, String>{
      if (query?.isNotEmpty ?? false) 'query': query!,
      if (state?.isNotEmpty ?? false) 'state': state!,
    };
    final path = Uri(
      path: 'admin/catalogue',
      queryParameters: parameters.isEmpty ? null : parameters,
    ).toString();
    final response = await _client.getList(path, bearerToken: await _token());
    return response
        .map(
          (item) => AdminCatalogueItem.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  @override
  Future<String> createTitle(Map<String, dynamic> input) async {
    final response = await _client.post(
      'admin/catalogue',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201, 204},
    );
    return response['id'] as String;
  }

  @override
  Future<AdminTitleDetail> detail(String titleId) async =>
      AdminTitleDetail.fromJson(
        await _client.get(
          'admin/catalogue/$titleId',
          bearerToken: await _token(),
        ),
      );

  @override
  Future<List<AdminAuditEvent>> audit(String titleId) async {
    final response = await _client.getList(
      'admin/catalogue/$titleId/audit',
      bearerToken: await _token(),
    );
    return response
        .map((item) => AdminAuditEvent.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> updateMetadata(
    String titleId,
    Map<String, dynamic> input,
  ) async {
    await _client.patch(
      'admin/catalogue/$titleId',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201, 204},
    );
  }

  @override
  Future<void> updateComingSoon(
    String titleId,
    Map<String, dynamic> input,
  ) async {
    await _client.patch(
      'admin/catalogue/$titleId/coming-soon',
      input,
      bearerToken: await _token(),
    );
  }

  @override
  Future<void> createEvidence(
    String titleId,
    Map<String, dynamic> input,
  ) async {
    await _client.post(
      'admin/catalogue/$titleId/rights-evidence',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201, 204},
    );
  }

  @override
  Future<void> updateEvidence(
    String evidenceId,
    Map<String, dynamic> input,
  ) async {
    await _client.patch(
      'admin/rights-evidence/$evidenceId',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201, 204},
    );
  }

  @override
  Future<void> action(
    String titleId,
    String action, [
    Map<String, dynamic> input = const {},
  ]) async {
    await _client.post(
      'admin/catalogue/$titleId/$action',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201, 204},
    );
  }

  @override
  Future<AdminMediaUploadSession> createMediaIngestion(String titleId) async =>
      AdminMediaUploadSession.fromJson(
        await _client.post(
          'admin/catalogue/$titleId/media-ingestion',
          const {},
          bearerToken: await _token(),
          acceptedStatuses: const {200, 201},
        ),
      );

  @override
  Future<AdminMediaIngestionJob?> currentMediaIngestion(String titleId) async {
    final response = await _client.get(
      'admin/catalogue/$titleId/media-ingestion/current',
      bearerToken: await _token(),
    );
    final job = response['job'];
    if (job == null) return null;
    return AdminMediaIngestionJob.fromJson(job as Map<String, dynamic>);
  }

  @override
  Future<List<AdminSeason>> seasons(String titleId) async {
    final response = await _client.getList(
      'admin/catalogue/$titleId/seasons',
      bearerToken: await _token(),
    );
    return response
        .map((item) => AdminSeason.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<void> createSeason(String titleId, Map<String, dynamic> input) async {
    await _client.post(
      'admin/catalogue/$titleId/seasons',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    );
  }

  @override
  Future<void> updateSeason(
    String titleId,
    String seasonId,
    Map<String, dynamic> input,
  ) async {
    await _client.patch(
      'admin/catalogue/$titleId/seasons/$seasonId',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    );
  }

  @override
  Future<AdminEpisode> createEpisode(
    String titleId,
    String seasonId,
    Map<String, dynamic> input,
  ) async => AdminEpisode.fromJson(
    await _client.post(
      'admin/catalogue/$titleId/seasons/$seasonId/episodes',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<void> updateEpisode(
    String titleId,
    String seasonId,
    String episodeId,
    Map<String, dynamic> input,
  ) async {
    await _client.patch(
      'admin/catalogue/$titleId/seasons/$seasonId/episodes/$episodeId',
      input,
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    );
  }

  @override
  Future<void> childAction(String path, String action) async {
    await _client.post(
      'admin/catalogue/$path/$action',
      const {},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    );
  }

  @override
  Future<AdminMediaUploadSession> createEpisodeMediaIngestion(
    String titleId,
    String seasonId,
    String episodeId,
  ) async => AdminMediaUploadSession.fromJson(
    await _client.post(
      'admin/catalogue/$titleId/seasons/$seasonId/episodes/$episodeId/media-ingestion',
      const {},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminMediaIngestionJob?> currentEpisodeMediaIngestion(
    String titleId,
    String seasonId,
    String episodeId,
  ) async {
    final response = await _client.get(
      'admin/catalogue/$titleId/seasons/$seasonId/episodes/$episodeId/media-ingestion/current',
      bearerToken: await _token(),
    );
    final job = response['job'];
    return job == null
        ? null
        : AdminMediaIngestionJob.fromJson(job as Map<String, dynamic>);
  }

  @override
  Future<AdminMediaIngestionJob> mediaIngestion(String ingestionId) async =>
      AdminMediaIngestionJob.fromJson(
        await _client.get(
          'admin/media-ingestion/$ingestionId',
          bearerToken: await _token(),
        ),
      );

  Future<AdminMediaIngestionJob> _ingestionAction(
    String ingestionId,
    String action,
  ) async => AdminMediaIngestionJob.fromJson(
    await _client.post(
      'admin/media-ingestion/$ingestionId/$action',
      const {},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminMediaIngestionJob> markMediaUploading(String ingestionId) =>
      _ingestionAction(ingestionId, 'uploading');

  @override
  Future<AdminMediaIngestionJob> reportMediaUploadFailed(String ingestionId) =>
      _ingestionAction(ingestionId, 'failed');

  @override
  Future<AdminMediaIngestionJob> cancelMediaIngestion(String ingestionId) =>
      _ingestionAction(ingestionId, 'cancel');

  @override
  Future<AdminMediaUploadSession> retryMediaIngestion(
    String ingestionId,
  ) async => AdminMediaUploadSession.fromJson(
    await _client.post(
      'admin/media-ingestion/$ingestionId/retry',
      const {},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminArtworkUploadSession> createArtworkUploadSession(
    String titleId,
    AdminArtworkType type,
    String mimeType,
    int fileSizeBytes,
  ) async => AdminArtworkUploadSession.fromJson(
    await _client.post(
      'admin/catalogue/$titleId/artwork/${type.apiValue}/upload-session',
      {'mimeType': mimeType, 'fileSizeBytes': fileSizeBytes},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminCatalogueArtwork> completeArtworkUpload(
    String titleId,
    AdminArtworkType type,
    String storageKey,
  ) async => AdminCatalogueArtwork.fromJson(
    await _client.post(
      'admin/catalogue/$titleId/artwork/${type.apiValue}/complete',
      {'storageKey': storageKey},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<void> removeArtwork(String titleId, AdminArtworkType type) async {
    await _client.delete(
      'admin/catalogue/$titleId/artwork/${type.apiValue}',
      bearerToken: await _token(),
      acceptedStatuses: const {200, 204},
    );
  }

  @override
  Future<List<AdminCaptionTrack>> captions(String titleId) async {
    final response = await _client.get(
      'admin/catalogue/$titleId/captions',
      bearerToken: await _token(),
    );
    return (response['tracks'] as List<dynamic>? ?? const [])
        .map((item) => AdminCaptionTrack.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<AdminCaptionUploadSession> createCaptionUploadSession(
    String titleId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) async => AdminCaptionUploadSession.fromJson(
    await _client.post(
      'admin/catalogue/$titleId/captions/upload-session',
      {
        'languageCode': language.code,
        'fileName': fileName,
        'mimeType': mimeType,
        'fileSizeBytes': fileSizeBytes,
      },
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminCaptionTrack> completeCaptionUpload(
    String titleId,
    String captionTrackId,
  ) async => AdminCaptionTrack.fromJson(
    await _client.post(
      'admin/catalogue/$titleId/captions/$captionTrackId/complete',
      const {},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminCaptionUploadSession> createCaptionReplacementUploadSession(
    String titleId,
    String captionTrackId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) async => AdminCaptionUploadSession.fromJson(
    await _client.post(
      'admin/catalogue/$titleId/captions/$captionTrackId/replacement-upload-session',
      {
        'languageCode': language.code,
        'fileName': fileName,
        'mimeType': mimeType,
        'fileSizeBytes': fileSizeBytes,
      },
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminCaptionTrack> completeCaptionReplacement(
    String titleId,
    String captionTrackId,
  ) async => AdminCaptionTrack.fromJson(
    await _client.post(
      'admin/catalogue/$titleId/captions/$captionTrackId/replacement-complete',
      const {},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<void> removeCaption(String titleId, String captionTrackId) async {
    await _client.delete(
      'admin/catalogue/$titleId/captions/$captionTrackId',
      bearerToken: await _token(),
      acceptedStatuses: const {200, 204},
    );
  }

  String _episodeCaptionPath(String titleId, String seasonId, String episodeId) =>
      'admin/catalogue/$titleId/seasons/$seasonId/episodes/$episodeId/captions';

  @override
  Future<List<AdminCaptionTrack>> episodeCaptions(
    String titleId,
    String seasonId,
    String episodeId,
  ) async {
    final response = await _client.get(
      _episodeCaptionPath(titleId, seasonId, episodeId),
      bearerToken: await _token(),
    );
    return (response['tracks'] as List<dynamic>? ?? const [])
        .map((item) => AdminCaptionTrack.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<AdminCaptionUploadSession> createEpisodeCaptionUploadSession(
    String titleId,
    String seasonId,
    String episodeId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) async => AdminCaptionUploadSession.fromJson(
    await _client.post(
      '${_episodeCaptionPath(titleId, seasonId, episodeId)}/upload-session',
      {
        'languageCode': language.code,
        'fileName': fileName,
        'mimeType': mimeType,
        'fileSizeBytes': fileSizeBytes,
      },
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminCaptionTrack> completeEpisodeCaptionUpload(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  ) async => AdminCaptionTrack.fromJson(
    await _client.post(
      '${_episodeCaptionPath(titleId, seasonId, episodeId)}/$captionTrackId/complete',
      const {},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminCaptionUploadSession>
  createEpisodeCaptionReplacementUploadSession(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
    AdminCaptionLanguage language,
    String fileName,
    String mimeType,
    int fileSizeBytes,
  ) async => AdminCaptionUploadSession.fromJson(
    await _client.post(
      '${_episodeCaptionPath(titleId, seasonId, episodeId)}/$captionTrackId/replacement-upload-session',
      {
        'languageCode': language.code,
        'fileName': fileName,
        'mimeType': mimeType,
        'fileSizeBytes': fileSizeBytes,
      },
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<AdminCaptionTrack> completeEpisodeCaptionReplacement(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  ) async => AdminCaptionTrack.fromJson(
    await _client.post(
      '${_episodeCaptionPath(titleId, seasonId, episodeId)}/$captionTrackId/replacement-complete',
      const {},
      bearerToken: await _token(),
      acceptedStatuses: const {200, 201},
    ),
  );

  @override
  Future<void> removeEpisodeCaption(
    String titleId,
    String seasonId,
    String episodeId,
    String captionTrackId,
  ) async {
    await _client.delete(
      '${_episodeCaptionPath(titleId, seasonId, episodeId)}/$captionTrackId',
      bearerToken: await _token(),
      acceptedStatuses: const {200, 204},
    );
  }
}
