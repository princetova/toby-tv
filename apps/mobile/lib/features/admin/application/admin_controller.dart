import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../data/admin_media_upload.dart';
import '../data/admin_artwork_upload.dart';
import '../data/admin_caption_upload.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return HttpAdminRepository(ref.watch(authApiClientProvider), () async {
    return ref.read(firebaseAuthGatewayProvider).getIdToken(forceRefresh: true);
  });
});

final adminSeriesRepositoryProvider = Provider<AdminSeriesRepository>((ref) {
  return HttpAdminRepository(ref.watch(authApiClientProvider), () async {
    return ref.read(firebaseAuthGatewayProvider).getIdToken(forceRefresh: true);
  });
});

final adminVideoPickerProvider = Provider<AdminVideoPicker>((ref) {
  return FilePickerAdminVideoPicker();
});

final adminDirectUploadClientProvider = Provider<AdminDirectUploadClient>((
  ref,
) {
  return HttpAdminDirectUploadClient();
});

final adminArtworkPickerProvider = Provider<AdminArtworkPicker>((ref) {
  return FilePickerAdminArtworkPicker();
});

final adminArtworkUploadClientProvider = Provider<AdminArtworkUploadClient>((
  ref,
) {
  return HttpAdminArtworkUploadClient();
});

final adminCaptionPickerProvider = Provider<AdminCaptionPicker>((ref) {
  return FilePickerAdminCaptionPicker();
});

final adminCaptionUploadClientProvider = Provider<AdminCaptionUploadClient>((
  ref,
) {
  return HttpAdminCaptionUploadClient();
});

final adminAccessSessionProvider = Provider<(String, String)?>((ref) {
  final auth = ref.watch(authControllerProvider).asData?.value;
  if (auth?.isAuthenticated != true ||
      auth?.user == null ||
      auth?.firebaseUid == null) {
    return null;
  }
  return (auth!.user!.id, auth.firebaseUid!);
});

final adminCapabilityLookupProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    if (ref.read(authControllerProvider).value?.isOffline != false) {
      throw const AuthApiException(
        code: 'OFFLINE',
        message: 'Connect to check admin access.',
      );
    }
    await ref.read(adminRepositoryProvider).dashboard();
    return true;
  },
);

// Session-only presentation hint, never permission to perform an Admin operation.
final adminAccessProvider = NotifierProvider<AdminAccessController, bool>(
  AdminAccessController.new,
);

class AdminAccessController extends Notifier<bool> {
  Future<void>? _pending;
  (String, String)? _validatedSession;
  var _generation = 0;
  @override
  bool build() {
    ref.watch(adminAccessSessionProvider);
    _generation++;
    _pending = null;
    _validatedSession = null;
    ref.onDispose(() => _generation++);
    return false;
  }

  Future<void> revalidate() {
    final session = ref.read(adminAccessSessionProvider);
    if (session != null && _validatedSession == session) {
      return Future.value();
    }
    if (_pending != null) return _pending!;
    late final Future<void> operation;
    operation = _check().whenComplete(() {
      if (identical(_pending, operation)) _pending = null;
    });
    return _pending = operation;
  }

  Future<void> _check() async {
    final session = ref.read(adminAccessSessionProvider);
    if (session == null) {
      state = false;
      return;
    }
    final generation = _generation;
    bool current() =>
        ref.mounted &&
        generation == _generation &&
        ref.read(adminAccessSessionProvider) == session;
    try {
      final allowed = await ref.read(adminCapabilityLookupProvider)();
      if (current()) {
        state = allowed;
        _validatedSession = session;
      }
    } on AuthApiException catch (error) {
      if (current() &&
          (error.statusCode == 401 ||
              error.statusCode == 403 ||
              const ['FORBIDDEN', 'UNAUTHORIZED'].contains(error.code))) {
        state = false;
        _validatedSession = session;
      }
      // Network failure is not proof of revocation. Every Admin API still checks access.
    } catch (_) {
      // Keep only this session's last confirmed presentation during transient failure.
    }
  }
}

final adminDashboardProvider = FutureProvider.autoDispose<AdminDashboard>(
  (ref) => ref.watch(adminRepositoryProvider).dashboard(),
  retry: (_, _) => null,
);
