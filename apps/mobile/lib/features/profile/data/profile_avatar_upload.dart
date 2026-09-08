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
import '../domain/viewing_profile.dart';

const avatarUploadFailure = AuthApiException(
  code: 'AVATAR_UPLOAD_FAILED',
  message:
      'The photo could not be confirmed. Check your connection and try again.',
);

abstract interface class ProfilePhotoPicker {
  Future<Uint8List?> pick();
}

class DeviceProfilePhotoPicker implements ProfilePhotoPicker {
  @override
  Future<Uint8List?> pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (file == null) return null;
    if (!const [
          'jpg',
          'jpeg',
          'png',
          'webp',
        ].contains(file.extension?.toLowerCase()) ||
        await file.length() > 20 * 1024 * 1024) {
      throw const AuthApiException(
        code: 'INVALID_PHOTO',
        message:
            'Choose a JPEG, PNG, or WebP photo up to 20 MB. HEIC is not supported.',
      );
    }
    try {
      return await resizeProfilePhoto(await file.readAsBytes());
    } on AuthApiException {
      rethrow;
    } catch (_) {
      throw const AuthApiException(
        code: 'INVALID_PHOTO',
        message: 'This photo could not be read. Choose another image.',
      );
    }
  }
}

// Flutter's image codec avoids a new image-processing dependency. Decode at
// avatar size and re-encode a single PNG frame, removing source metadata.
Future<Uint8List> resizeProfilePhoto(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
    throw avatarUploadFailure;
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    if (descriptor.width > 12000 ||
        descriptor.height > 12000 ||
        descriptor.width * descriptor.height > 48000000) {
      throw avatarUploadFailure;
    }
    final scale =
        512 /
        (descriptor.width > descriptor.height
            ? descriptor.width
            : descriptor.height);
    codec = await descriptor.instantiateCodec(
      targetWidth: scale < 1
          ? (descriptor.width * scale).round().clamp(1, 512)
          : descriptor.width,
      targetHeight: scale < 1
          ? (descriptor.height * scale).round().clamp(1, 512)
          : descriptor.height,
    );
    image = (await codec.getNextFrame()).image;
    final encoded = await image.toByteData(format: ui.ImageByteFormat.png);
    if (encoded == null || encoded.lengthInBytes > 2 * 1024 * 1024) {
      throw avatarUploadFailure;
    }
    return encoded.buffer.asUint8List(
      encoded.offsetInBytes,
      encoded.lengthInBytes,
    );
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}

abstract interface class ProfileAvatarRepository {
  Future<ViewingProfile> upload(Uint8List pngBytes);
  Future<ViewingProfile> remove();
}

class HttpProfileAvatarRepository implements ProfileAvatarRepository {
  HttpProfileAvatarRepository(this._api, this._firebase, this._upload);
  final AuthApiClient _api;
  final FirebaseAuthGateway _firebase;
  final AdminArtworkUploadClient _upload;

  Future<T> _authorized<T>(Future<T> Function(String) action) async {
    try {
      return await action(await _firebase.getIdToken());
    } on AuthApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      return action(await _firebase.getIdToken(forceRefresh: true));
    }
  }

  @override
  Future<ViewingProfile> upload(Uint8List pngBytes) async {
    if (pngBytes.isEmpty || pngBytes.length > 2 * 1024 * 1024) {
      throw avatarUploadFailure;
    }
    final session = await _authorized(
      (token) => _api.post(
        'profile/avatar/uploads',
        {'mimeType': 'image/png', 'fileSizeBytes': pngBytes.length},
        bearerToken: token,
        acceptedStatuses: const {201},
      ),
    );
    try {
      final url = Uri.parse(session['uploadUrl'] as String);
      final id = session['uploadId'] as String;
      if (url.scheme != 'https' ||
          !url.hasAuthority ||
          url.userInfo.isNotEmpty ||
          !RegExp(r'^[a-fA-F0-9-]{36}$').hasMatch(id)) {
        throw avatarUploadFailure;
      }
      final headers = Map<String, String>.from(
        session['requiredHeaders'] as Map,
      );
      if (headers.length != 1 || headers['content-type'] != 'image/png') {
        throw avatarUploadFailure;
      }
      await _upload
          .upload(
            artwork: PickedAdminArtwork(
              name: 'photo.png',
              bytes: pngBytes,
              mimeType: 'image/png',
            ),
            uploadUrl: url,
            headers: headers,
            onProgress: (_) {},
          )
          .timeout(const Duration(minutes: 2));
      final result = await _authorized(
        (token) => _api.post(
          'profile/avatar/uploads/$id/complete',
          {},
          bearerToken: token,
          acceptedStatuses: const {201},
        ),
      );
      return ViewingProfile.fromJson(result);
    } on AuthApiException {
      rethrow;
    } catch (_) {
      throw avatarUploadFailure;
    }
  }

  @override
  Future<ViewingProfile> remove() async => ViewingProfile.fromJson(
    await _authorized(
      (token) => _api.delete('profile/avatar', bearerToken: token),
    ),
  );
}

final profilePhotoPickerProvider = Provider<ProfilePhotoPicker>(
  (_) => DeviceProfilePhotoPicker(),
);
final profileAvatarRepositoryProvider = Provider<ProfileAvatarRepository>((
  ref,
) {
  final client = http.Client();
  ref.onDispose(client.close);
  return HttpProfileAvatarRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
    HttpAdminArtworkUploadClient(client: client),
  );
});
