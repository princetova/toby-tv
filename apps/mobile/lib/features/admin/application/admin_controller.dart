import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../auth/domain/auth_models.dart';
import '../data/admin_media_upload.dart';
import '../data/admin_artwork_upload.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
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

final adminAccessProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    await ref.watch(adminRepositoryProvider).dashboard();
    return true;
  } on AuthApiException catch (error) {
    if (error.code == 'FORBIDDEN' || error.code == 'UNAUTHORIZED') return false;
    return false;
  } catch (_) {
    return false;
  }
}, retry: (_, _) => null);

final adminDashboardProvider = FutureProvider.autoDispose<AdminDashboard>(
  (ref) => ref.watch(adminRepositoryProvider).dashboard(),
  retry: (_, _) => null,
);
