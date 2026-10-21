import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../domain/auth_models.dart';

class AuthApiClient {
  AuthApiClient({required this.client, Uri? baseUri})
    : _baseUri = baseUri ?? _defaultBaseUri;

  static Uri get _defaultBaseUri {
    const configured = String.fromEnvironment('API_BASE_URL');
    if (configured.isNotEmpty) {
      return _withTrailingSlash(Uri.parse(configured));
    }
    final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : 'localhost';
    return Uri.parse('http://$host:3000/api/v1/');
  }

  final http.Client client;
  final Uri _baseUri;

  /// A protected API request should fail visibly rather than leave the sign-in
  /// screen pending forever. Individual flows may provide clearer context for
  /// this timeout, but they all share this transport boundary.
  static const requestTimeout = Duration(seconds: 15);

  Future<http.StreamedResponse> openEventStream(
    String path, {
    required String bearerToken,
  }) async {
    try {
      final request = http.Request('GET', _baseUri.resolve(path));
      request.headers.addAll({
        'accept': 'text/event-stream',
        'authorization': 'Bearer $bearerToken',
        'cache-control': 'no-cache',
      });
      final response = await client
          .send(request)
          .timeout(requestTimeout);
      if (response.statusCode != 200) {
        final raw = await response.stream.bytesToString();
        final decoded = raw.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(raw) as Map<String, dynamic>;
        throw _toApiException(decoded, response.statusCode);
      }
      return response;
    } on AuthApiException {
      rethrow;
    } on TimeoutException {
      throw const AuthApiException(
        code: 'NETWORK_TIMEOUT',
        message:
            'The realtime connection took too long. Check your connection.',
      );
    } on FormatException {
      throw const AuthApiException(
        code: 'INVALID_RESPONSE',
        message: 'TOBY TV received an unexpected server response.',
      );
    } catch (_) {
      throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message: 'Unable to connect to TOBY TV realtime updates.',
      );
    }
  }

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    required String bearerToken,
    Set<int> acceptedStatuses = const {200},
    void Function(int statusCode)? onResponseStatus,
  }) async {
    try {
      final response = await client
          .post(
            _baseUri.resolve(path),
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $bearerToken',
            },
            body: jsonEncode(body),
          )
          .timeout(requestTimeout);
      onResponseStatus?.call(response.statusCode);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (!acceptedStatuses.contains(response.statusCode)) {
        throw _toApiException(decoded, response.statusCode);
      }
      return decoded;
    } on AuthApiException {
      rethrow;
    } on TimeoutException {
      throw const AuthApiException(
        code: 'NETWORK_TIMEOUT',
        message:
            'The request took too long. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthApiException(
        code: 'INVALID_RESPONSE',
        message: 'TOBY TV received an unexpected server response.',
      );
    } catch (_) {
      throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message:
            'Unable to reach TOBY TV. Check your connection and try again.',
      );
    }
  }

  Future<Map<String, dynamic>> get(
    String path, {
    required String bearerToken,
    Set<int> acceptedStatuses = const {200},
    void Function(int statusCode)? onResponseStatus,
  }) async {
    try {
      final response = await client
          .get(
            _baseUri.resolve(path),
            headers: {'authorization': 'Bearer $bearerToken'},
          )
          .timeout(requestTimeout);
      onResponseStatus?.call(response.statusCode);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (!acceptedStatuses.contains(response.statusCode)) {
        throw _toApiException(decoded, response.statusCode);
      }
      return decoded;
    } on AuthApiException {
      rethrow;
    } on http.ClientException {
      throw const AuthApiException(
        code: 'NETWORK_CONNECTION',
        message:
            'Unable to reach TOBY TV. Check your connection and try again.',
      );
    } on TimeoutException {
      throw const AuthApiException(
        code: 'NETWORK_TIMEOUT',
        message:
            'The request took too long. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthApiException(
        code: 'INVALID_RESPONSE',
        message: 'TOBY TV received an unexpected server response.',
      );
    } catch (_) {
      throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message:
            'Unable to reach TOBY TV. Check your connection and try again.',
      );
    }
  }

  Future<List<dynamic>> getList(
    String path, {
    required String bearerToken,
    Set<int> acceptedStatuses = const {200},
  }) async {
    try {
      final response = await client
          .get(
            _baseUri.resolve(path),
            headers: {'authorization': 'Bearer $bearerToken'},
          )
          .timeout(requestTimeout);
      final decoded = response.body.isEmpty
          ? <dynamic>[]
          : jsonDecode(utf8.decode(response.bodyBytes));
      if (!acceptedStatuses.contains(response.statusCode)) {
        throw _toApiException(
          decoded is Map<String, dynamic> ? decoded : const {},
          response.statusCode,
        );
      }
      if (decoded is! List<dynamic>) {
        throw const FormatException('Expected a list response.');
      }
      return decoded;
    } on AuthApiException {
      rethrow;
    } on TimeoutException {
      throw const AuthApiException(
        code: 'NETWORK_TIMEOUT',
        message:
            'The request took too long. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthApiException(
        code: 'INVALID_RESPONSE',
        message: 'TOBY TV received an unexpected server response.',
      );
    } catch (_) {
      throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message:
            'Unable to reach TOBY TV. Check your connection and try again.',
      );
    }
  }

  Future<Map<String, dynamic>> patch(
    String path,
    Map<String, dynamic> body, {
    required String bearerToken,
    Set<int> acceptedStatuses = const {200},
  }) async {
    try {
      final response = await client
          .patch(
            _baseUri.resolve(path),
            headers: {
              'content-type': 'application/json',
              'authorization': 'Bearer $bearerToken',
            },
            body: jsonEncode(body),
          )
          .timeout(requestTimeout);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (!acceptedStatuses.contains(response.statusCode)) {
        throw _toApiException(decoded, response.statusCode);
      }
      return decoded;
    } on AuthApiException {
      rethrow;
    } on TimeoutException {
      throw const AuthApiException(
        code: 'NETWORK_TIMEOUT',
        message:
            'The request took too long. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthApiException(
        code: 'INVALID_RESPONSE',
        message: 'TOBY TV received an unexpected server response.',
      );
    } catch (_) {
      throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message:
            'Unable to reach TOBY TV. Check your connection and try again.',
      );
    }
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    required String bearerToken,
    Map<String, dynamic>? body,
    Set<int> acceptedStatuses = const {200},
  }) async {
    try {
      final response = await client
          .delete(
            _baseUri.resolve(path),
            headers: {
              'authorization': 'Bearer $bearerToken',
              if (body != null) 'content-type': 'application/json',
            },
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(requestTimeout);
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (!acceptedStatuses.contains(response.statusCode)) {
        throw _toApiException(decoded, response.statusCode);
      }
      return decoded;
    } on AuthApiException {
      rethrow;
    } on TimeoutException {
      throw const AuthApiException(
        code: 'NETWORK_TIMEOUT',
        message:
            'The request took too long. Check your connection and try again.',
      );
    } on FormatException {
      throw const AuthApiException(
        code: 'INVALID_RESPONSE',
        message: 'TOBY TV received an unexpected server response.',
      );
    } catch (_) {
      throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message:
            'Unable to reach TOBY TV. Check your connection and try again.',
      );
    }
  }

  AuthApiException _toApiException(Map<String, dynamic> body, int statusCode) {
    final error = body['error'];
    if (error is Map<String, dynamic>) {
      return AuthApiException(
        code: error['code'] as String? ?? 'REQUEST_FAILED',
        message:
            error['message'] as String? ??
            'The request could not be completed.',
        details: error['details'] as List<dynamic>? ?? const [],
        statusCode: statusCode,
      );
    }
    return AuthApiException(
      code: 'HTTP_$statusCode',
      message: 'The request could not be completed.',
      statusCode: statusCode,
    );
  }

  static Uri _withTrailingSlash(Uri value) {
    return value.path.endsWith('/')
        ? value
        : value.replace(path: '${value.path}/');
  }
}
