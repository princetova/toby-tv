import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/admin/data/admin_users_repository.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';

void main() {
  test('loads summary using the authenticated Admin endpoint', () async {
    final repository = _repository((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/admin/users/summary');
      expect(request.headers['authorization'], 'Bearer token');
      return http.Response(
        jsonEncode({'registeredAccounts': 7, 'viewingProfiles': 5}),
        200,
      );
    });

    final summary = await repository.summary();

    expect(summary.registeredAccounts, 7);
    expect(summary.viewingProfiles, 5);
  });

  test(
    'encodes bounded search pagination and parses only safe fields',
    () async {
    final repository = _repository((request) async {
        expect(request.url.path, '/api/v1/admin/users');
        expect(request.url.queryParameters, {
          'query': 'Ada',
          'cursor': 'next-page',
          'limit': '20',
        });
        return http.Response(
          jsonEncode({
            'items': [
              {
                'id': 'profile-id',
                'profileName': 'Ada',
                'avatarUrl': 'https://avatars.example.test/ada.webp',
                'createdAt': '2026-10-26T10:00:00.000Z',
                'status': 'ACTIVE',
              },
            ],
            'nextCursor': 'following-page',
          }),
          200,
        );
      });

      final page = await repository.users(query: ' Ada ', cursor: 'next-page');

      expect(page.items.single.profileName, 'Ada');
      expect(page.items.single.status, 'ACTIVE');
      expect(page.nextCursor, 'following-page');
    },
  );
}

HttpAdminUsersRepository _repository(
  Future<http.Response> Function(http.Request) handler,
) => HttpAdminUsersRepository(
  AuthApiClient(
    client: MockClient(handler),
    baseUri: Uri.parse('https://api.example.test/api/v1/'),
  ),
  () async => 'token',
);
