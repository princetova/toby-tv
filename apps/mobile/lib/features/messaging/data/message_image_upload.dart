import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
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
    this.sourceName,
    this.preparationError,
    this.retryPreparation,
    this.completePreparation,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final String? sourceName;
  final String? preparationError;
  final Future<PreparedPrivateMessageImage> Function()? retryPreparation;
  final Future<PreparedPrivateMessageImage> Function()? completePreparation;

  bool get isPreparationPending => completePreparation != null;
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

abstract interface class MultiPrivateMessageImagePicker {
  Future<List<PreparedPrivateMessageImage>> pickMany();
}

class DevicePrivateMessageImagePicker
    implements PrivateMessageImagePicker, MultiPrivateMessageImagePicker {
  const DevicePrivateMessageImagePicker({this.selectFiles, this.onDiagnostic});

  final Future<List<PlatformFile>> Function()? selectFiles;
  // Diagnostic metadata stays local; never includes blob URIs or file paths.
  final void Function(Map<String, Object?> event)? onDiagnostic;
  @override
  Future<PreparedPrivateMessageImage?> pick() async {
    final selected = await pickMany();
    return selected.isEmpty ? null : selected.first;
  }

  @override
  Future<List<PreparedPrivateMessageImage>> pickMany() async {
    final files =
        await (selectFiles?.call() ??
            FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
            ));
    if (files.isEmpty) return const [];
    if (files.length > 10) {
      throw const MessageImageUploadFailure('Choose up to 10 photos.');
    }
    final staged = <PreparedPrivateMessageImage>[];
    for (var index = 0; index < files.length; index++) {
      final file = files[index];
      staged.add(await _stage(file, index));
    }
    return staged;
  }

  Future<PreparedPrivateMessageImage> _stage(
    PlatformFile file,
    int index,
  ) async {
    var stage = 'validate';
    int? size;
    String? mime;
    try {
      size = await file.length();
      if (!const {
            'jpg',
            'jpeg',
            'png',
            'webp',
          }.contains(file.extension?.toLowerCase()) ||
          size > 50 * 1024 * 1024) {
        throw const MessageImageUploadFailure(
          'Choose JPEG, PNG, or WebP photos. HEIC is not supported.',
        );
      }
      stage = 'read bytes';
      final bytes = await file.readAsBytes();
      size = bytes.length;
      stage = 'decode/normalize';
      final detectedMime = privateMessageImageMime(bytes);
      mime = detectedMime;
      if (detectedMime == null) {
        throw const MessageImageUploadFailure(
          'Choose a valid JPEG, PNG, or WebP photo.',
        );
      }
      return PreparedPrivateMessageImage(
        bytes: bytes,
        width: 1,
        height: 1,
        sourceName: file.name,
        completePreparation: () =>
            _normalize(
              file: file,
              index: index,
              bytes: bytes,
              mime: detectedMime,
            ),
      );
    } catch (error) {
      onDiagnostic?.call({
        'index': index,
        'filename': file.name,
        'extension': file.extension,
        'mime': mime,
        'bytes': size,
        'stage': stage,
        'exception': error.runtimeType.toString(),
      });
      return _failedImage(file, index, stage);
    }
  }

  Future<PreparedPrivateMessageImage> _normalize({
    required PlatformFile file,
    required int index,
    required Uint8List bytes,
    required String mime,
  }) async {
    int? sourceWidth;
    int? sourceHeight;
    try {
      final image = await normalizePrivateMessageImage(
        bytes,
        onDimensions: (width, height) {
          sourceWidth = width;
          sourceHeight = height;
        },
      );
      onDiagnostic?.call({
        'index': index,
        'filename': file.name,
        'extension': file.extension,
        'mime': mime,
        'bytes': bytes.length,
        'width': image.width,
        'height': image.height,
        'sourceWidth': sourceWidth,
        'sourceHeight': sourceHeight,
        'stage': 'ready',
      });
      return PreparedPrivateMessageImage(
        bytes: image.bytes,
        width: image.width,
        height: image.height,
        sourceName: file.name,
      );
    } catch (error) {
      onDiagnostic?.call({
        'index': index,
        'filename': file.name,
        'extension': file.extension,
        'mime': mime,
        'bytes': bytes.length,
        'stage': 'decode/normalize',
        'sourceWidth': sourceWidth,
        'sourceHeight': sourceHeight,
        'exception': error.runtimeType.toString(),
      });
      return _failedImage(file, index, 'decode/normalize');
    }
  }

  PreparedPrivateMessageImage _failedImage(
    PlatformFile file,
    int index,
    String stage,
  ) => PreparedPrivateMessageImage(
    bytes: Uint8List(0),
    width: 1,
    height: 1,
    sourceName: file.name,
    preparationError:
        'Photo ${index + 1} could not be processed ($stage). Remove it or retry.',
    retryPreparation: () async {
      final staged = await _stage(file, index);
      return staged.completePreparation?.call() ?? staged;
    },
  );
}

String? privateMessageImageMime(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 137 &&
      bytes[1] == 80 &&
      bytes[2] == 78 &&
      bytes[3] == 71) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 255 &&
      bytes[1] == 216 &&
      bytes[2] == 255) {
    return 'image/jpeg';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
      String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

// Decoding and PNG re-encoding strips source EXIF/application metadata. The
// Flutter image codec supplies the decoded pixel orientation used for output.
Future<PreparedPrivateMessageImage> normalizePrivateMessageImage(
  Uint8List source, {
  void Function(int width, int height)? onDimensions,
}) async {
  if (source.isEmpty || source.length > 50 * 1024 * 1024) {
    throw const MessageImageUploadFailure('This photo is too large.');
  }
  for (final longEdge in const [2048, 1792, 1536, 1280, 1024, 768]) {
    // Unlike ImageDescriptor dimension getters, this API is supported
    // by both native Flutter and CanvasKit/Skwasm. It owns the buffer.
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(source),
      getTargetSize: (width, height) {
        onDimensions?.call(width, height);
        if (width < 1 ||
            height < 1 ||
            width > 24000 ||
            height > 24000 ||
            width * height > 100000000) {
          throw const MessageImageUploadFailure(
            'This photo has unsupported dimensions.',
          );
        }
        final scale = longEdge / (width > height ? width : height);
        return ui.TargetImageSize(
          width: scale >= 1
              ? width
              : (width * scale).round().clamp(1, longEdge),
          height: scale >= 1
              ? height
              : (height * scale).round().clamp(1, longEdge),
        );
      },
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
}

abstract interface class MessageImageUploadRepository {
  Future<ApprovedPrivateMessageImage> upload({
    required String recipientPublicProfileId,
    required PreparedPrivateMessageImage image,
    required void Function(double progress) onProgress,
    required bool Function() isCancelled,
  });
  Future<void> cancel(String uploadId);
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

  @override
  Future<void> cancel(String uploadId) => _cancel(uploadId);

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
  (_) => DevicePrivateMessageImagePicker(
    onDiagnostic:
        !kReleaseMode && const bool.fromEnvironment('TOBY_MESSAGE_IMAGES')
        ? (event) => debugPrint('message-image ${jsonEncode(event)}')
        : null,
  ),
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
