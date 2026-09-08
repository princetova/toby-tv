import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';
import '../domain/comment_report_models.dart';

abstract interface class CommentReportsRepository {
  Future<AdminReportPage> list(ReportFilter filter, {String? cursor});
  Future<ReportActionResult> act(String commentId, ReportAction action);
}

class HttpCommentReportsRepository implements CommentReportsRepository {
  const HttpCommentReportsRepository(this._api, this._firebase);
  final AuthApiClient _api;
  final FirebaseAuthGateway _firebase;
  @override
  Future<AdminReportPage> list(ReportFilter filter, {String? cursor}) =>
      _authorized(
        (token) async => AdminReportPage.fromJson(
          await _api.get(
            Uri(
              path: 'admin/comment-reports',
              queryParameters: {
                'state': filter.apiValue,
                'limit': '20',
                'cursor': ?cursor,
              },
            ).toString(),
            bearerToken: token,
          ),
        ),
      );
  @override
  Future<ReportActionResult> act(
    String commentId,
    ReportAction action,
  ) => _authorized(
    (token) async => ReportActionResult.fromJson(
      await _api.post(
        'admin/comment-reports/${Uri.encodeComponent(commentId)}/${action.name}',
        const {},
        bearerToken: token,
        acceptedStatuses: const {200, 201},
      ),
    ),
  );
  Future<T> _authorized<T>(Future<T> Function(String) request) async {
    final token = await _firebase.getIdToken();
    try {
      return await request(token);
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}
