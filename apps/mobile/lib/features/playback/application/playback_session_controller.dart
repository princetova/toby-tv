import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/playback_session_repository.dart';

final playbackSessionRepositoryProvider = Provider<PlaybackSessionRepository>(
  (ref) => HttpPlaybackSessionRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);
