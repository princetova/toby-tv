import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/admin/data/admin_repository.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';

void main() {
  group('HttpAdminRepository successful mutation responses', () {
    for (final status in const [200, 201, 204]) {
      test('accepts $status for lifecycle actions', () async {
        final repository = _repository(status);

        await repository.action('title-id', 'publish');
      });

      test('accepts $status for rights evidence creation', () async {
        final repository = _repository(status);

        await repository.createEvidence('title-id', const {});
      });

      test('accepts $status for rights evidence updates', () async {
        final repository = _repository(status);

        await repository.updateEvidence('evidence-id', const {});
      });

      test('accepts $status for metadata updates', () async {
        final repository = _repository(status);

        await repository.updateMetadata('title-id', const {});
      });
    }
  });
}

HttpAdminRepository _repository(int statusCode) {
  final client = MockClient((request) async {
    expect(request.headers['authorization'], 'Bearer token');
    return http.Response(statusCode == 204 ? '' : '{}', statusCode);
  });
  return HttpAdminRepository(
    AuthApiClient(
      client: client,
      baseUri: Uri.parse('https://api.example.test/api/v1/'),
    ),
    () async => 'token',
  );
}
