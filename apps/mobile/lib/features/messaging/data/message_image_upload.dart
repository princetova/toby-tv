import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../admin/data/admin_artwork_upload.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/data/auth_api_client.dart';
import '../../auth/data/firebase_auth_gateway.dart';
import '../../auth/domain/auth_models.dart';

const privateMessageImageMaxBytes = 4 * 1024 * 1024;
const privateMessageImageMaxEdge = 2048;

class PreparedPrivateMessageImage {
  const PreparedPrivateMessageImage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

class ApprovedPrivateMessageImage {
  const ApprovedPrivateMessageImage({
    required this.uploadId,
    required this.width,
    required this.height,
  });

  final String uploadId;
  final int width;
  final int height;
}

abstract interface class PrivateMessageImagePicker {
  Future<PreparedPrivateMessageImage?> pick();
}

class DevicePrivateMessageImagePicker implements PrivateMessageImagePicker {
  @override
  Future<PreparedPrivateMessageImage?> pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (file == null) return null;
    if (!const {
          'jpg',
          'jpeg',
          'png',
          'webp',
        }.contains(file.extension?.toLowerCase()) ||
        await file.length() > 50 * 1024 * 1024) {
      throw const MessageImageUploadFailure(
        'Choose a JPEG, PNG, or WebP photo. HEIC is not supported.',
      );
    }
    try {
      return normalizePrivateMessageImage(await file.readAsBytes());
    } on MessageImageUploadFailure {
      rethrow;
    } catch (_) {
      throw const MessageImageUploadFailure(
        'This photo could not be processed. Choose another image.',
      );
    }
  }
}

// Decoding and PNG re-encoding strips source EXIF/application metadata. The
// Flutter image codec supplies the decoded pixel orientation used for output.
Future<PreparedPrivateMessageImage> normalizePrivateMessageImage(
  Uint8List source,
) async {
  if (source.isEmpty || source.length > 50 * 1024 * 1024) {
    throw const MessageImageUploadFailure('This photo is too large.');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(source);
  ui.ImageDescriptor? descriptor;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    if (descriptor.width < 1 ||
        descriptor.height < 1 ||
        descriptor.width > 24000 ||
        descriptor.height > 24000 ||
        descriptor.width * descriptor.height > 100000000) {
      throw const MessageImageUploadFailure(
        'This photo has unsupported dimensions.',
      );
    }
    final sourceLongEdge = descriptor.width > descriptor.height
        ? descriptor.width
        : descriptor.height;
    final firstEdge = sourceLongEdge.clamp(1, privateMessageImageMaxEdge);
    final candidates = <int>{
      firstEdge,
      if (firstEdge > 1792) 1792,
      if (firstEdge > 1536) 1536,
      if (firstEdge > 1280) 1280,
      if (firstEdge > 1024) 1024,
      if (firstEdge > 768) 768,
    };
    for (final longEdge in candidates) {
      final scale = longEdge / sourceLongEdge;
      final targetWidth = (descriptor.width * scale).round().clamp(1, longEdge);
      final targetHeight = (descriptor.height * scale).round().clamp(
        1,
        longEdge,
      );
      final codec = await descriptor.instantiateCodec(
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
      ui.Image? image;
      try {
        image = (await codec.getNextFrame()).image;
        final encoded = await image.toByteData(format: ui.ImageByteFormat.png);
        if (encoded != null &&
            encoded.lengthInBytes <= privateMessageImageMaxBytes) {
          return PreparedPrivateMessageImage(
            bytes: encoded.buffer.asUint8List(
              encoded.offsetInBytes,
              encoded.lengthInBytes,
            ),
            width: image.width,
            height: image.height,
          );
        }
      } finally {
        image?.dispose();
        codec.dispose();
      }
    }
    throw const MessageImageUploadFailure(
      'This photo could not be compressed below 4 MB.',
    );
  } finally {
    descriptor?.dispose();
    buffer.dispose();
  }
}

abstract interface class MessageImageUploadRepository {
  Future<ApprovedPrivateMessageImage> upload({
    required String recipientPublicProfileId,
    required PreparedPrivateMessageImage image,
    required void Function(double progress) onProgress,
    required bool Function() isCancelled,
  });
}

class HttpMessageImageUploadRepository implements MessageImageUploadRepository {
  const HttpMessageImageUploadRepository(this._api, this._firebase, this._put);

  final AuthApiClient _api;
  final FirebaseAuthGateway _firebase;
  final AdminArtworkUploadClient _put;

  @override
  Future<ApprovedPrivateMessageImage> upload({
    required String recipientPublicProfileId,
    required PreparedPrivateMessageImage image,
    required void Function(double progress) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (image.bytes.isEmpty ||
        image.bytes.length > privateMessageImageMaxBytes ||
        image.width < 1 ||
        image.width > privateMessageImageMaxEdge ||
        image.height < 1 ||
        image.height > privateMessageImageMaxEdge) {
      throw const MessageImageUploadFailure('This photo is not valid.');
    }
    final session = await _authorized(
      (token) => _api.post(
        'messages/images/uploads',
        {
          'recipientPublicProfileId': recipientPublicProfileId,
          'mimeType': 'image/png',
          'fileSizeBytes': image.bytes.length,
        },
        bearerToken: token,
        acceptedStatuses: const {201},
      ),
    );
    final uploadId = session['uploadId'] as String? ?? '';
    try {
      final uploadUrl = Uri.parse(session['uploadUrl'] as String);
      final headers = Map<String, String>.from(
        session['requiredHeaders'] as Map,
      );
      if (!_uuid.hasMatch(uploadId) ||
          uploadUrl.scheme != 'https' ||
          !uploadUrl.hasAuthority ||
          uploadUrl.userInfo.isNotEmpty ||
          headers.length != 1 ||
          headers['content-type'] != 'image/png') {
        throw const MessageImageUploadFailure(
          'The photo upload could not be authorized.',
        );
      }
      if (isCancelled()) {
        await _cancel(uploadId);
        throw const MessageImageUploadCancelled();
      }
      await _put.upload(
        artwork: PickedAdminArtwork(
          name: 'message-photo.png',
          bytes: image.bytes,
          mimeType: 'image/png',
        ),
        uploadUrl: uploadUrl,
        headers: headers,
        onProgress: onProgress,
      );
      if (isCancelled()) {
        await _cancel(uploadId);
        throw const MessageImageUploadCancelled();
      }
      final confirmed = await _authorized(
        (token) => _api.post(
          'messages/images/uploads/$uploadId/complete',
          const {},
          bearerToken: token,
          acceptedStatuses: const {200, 201},
        ),
      );
      if (isCancelled()) {
        await _cancel(uploadId);
        throw const MessageImageUploadCancelled();
      }
      final width = confirmed['width'] as int? ?? 0;
      final height = confirmed['height'] as int? ?? 0;
      if (confirmed['uploadId'] != uploadId ||
          width < 1 ||
          width > privateMessageImageMaxEdge ||
          height < 1 ||
          height > privateMessageImageMaxEdge) {
        throw const MessageImageUploadFailure(
          'The uploaded photo could not be confirmed.',
        );
      }
      return ApprovedPrivateMessageImage(
        uploadId: uploadId,
        width: width,
        height: height,
      );
    } on MessageImageUploadCancelled {
      rethrow;
    } on AuthApiException {
      rethrow;
    } catch (_) {
      throw const MessageImageUploadFailure(
        'Photo upload failed. Check your connection and try again.',
      );
    }
  }

  Future<void> _cancel(String uploadId) async {
    try {
      await _authorized(
        (token) => _api.delete(
          'messages/images/uploads/$uploadId',
          bearerToken: token,
        ),
      );
    } catch (_) {
      // The short server expiry remains the fallback orphan boundary.
    }
  }

  Future<T> _authorized<T>(Future<T> Function(String token) request) async {
    try {
      return await request(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return request(await _firebase.getIdToken(forceRefresh: true));
    }
  }
}

class MessageImageUploadFailure implements Exception {
  const MessageImageUploadFailure(this.message);
  final String message;
}

class MessageImageUploadCancelled implements Exception {
  const MessageImageUploadCancelled();
}

final privateMessageImagePickerProvider = Provider<PrivateMessageImagePicker>(
  (_) => DevicePrivateMessageImagePicker(),
);

final messageImageUploadRepositoryProvider =
    Provider<MessageImageUploadRepository>((ref) {
      final client = http.Client();
      ref.onDispose(client.close);
      return HttpMessageImageUploadRepository(
        ref.watch(authApiClientProvider),
        ref.watch(firebaseAuthGatewayProvider),
        HttpAdminArtworkUploadClient(client: client),
      );
    });

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
);
