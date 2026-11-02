import '../../auth/data/auth_api_client.dart';
import '../domain/admin_users_models.dart';

abstract interface class AdminUsersRepository {
  Future<AdminUsersSummary> summary();

  Future<AdminUsersPage> users({String? query, String? cursor, int limit = 20});
}

class HttpAdminUsersRepository implements AdminUsersRepository {
  const HttpAdminUsersRepository(this._client, this._tokenProvider);

  final AuthApiClient _client;
  final Future<String> Function() _tokenProvider;

  @override
  Future<AdminUsersSummary> summary() async => AdminUsersSummary.fromJson(
    await _client.get(
      'admin/users/summary',
      bearerToken: await _tokenProvider(),
    ),
  );

  @override
  Future<AdminUsersPage> users({
    String? query,
    String? cursor,
    int limit = 20,
  }) async {
    final parameters = <String, String>{
      if (query?.trim().isNotEmpty ?? false) 'query': query!.trim(),
      if (cursor?.isNotEmpty ?? false) 'cursor': cursor!,
      'limit': '$limit',
    };
    final path = Uri(
      path: 'admin/users',
      queryParameters: parameters,
    ).toString();
    return AdminUsersPage.fromJson(
      await _client.get(path, bearerToken: await _tokenProvider()),
    );
  }
}
