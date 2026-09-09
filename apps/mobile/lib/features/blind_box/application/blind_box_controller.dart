import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/blind_box_repository.dart';
import '../domain/blind_box_models.dart';

final blindBoxRepositoryProvider = Provider<BlindBoxRepository>(
  (ref) => HttpBlindBoxRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

final blindBoxProvider = NotifierProvider.autoDispose
    .family<BlindBoxController, BlindBoxState, String>(BlindBoxController.new);

class BlindBoxState {
  const BlindBoxState({
    this.mood,
    this.pick,
    this.loading = false,
    this.attempted = false,
    this.error,
  });

  final BlindBoxMood? mood;
  final BlindBoxPick? pick;
  final bool loading;
  final bool attempted;
  final String? error;
}

class BlindBoxController extends Notifier<BlindBoxState> {
  BlindBoxController(this.ownerKey);

  final String ownerKey;
  Future<void>? _activePick;
  var _generation = 0;

  @override
  BlindBoxState build() {
    ref.onDispose(() => _generation++);
    return const BlindBoxState();
  }

  Future<void> select(BlindBoxMood mood) => _request(mood);

  Future<void> shuffle() {
    final mood = state.mood;
    return mood == null ? Future.value() : _request(mood);
  }

  void chooseAnotherMood() {
    if (state.loading) return;
    state = const BlindBoxState();
  }

  Future<void> _request(BlindBoxMood mood) {
    final active = _activePick;
    if (active != null) return active;
    final generation = ++_generation;
    state = BlindBoxState(
      mood: mood,
      pick: state.pick,
      loading: true,
      attempted: true,
    );
    late final Future<void> operation;
    operation =
        (() async {
          try {
            final confirmed = await ref
                .read(blindBoxRepositoryProvider)
                .pick(mood);
            if (!ref.mounted || generation != _generation) return;
            state = BlindBoxState(mood: mood, pick: confirmed, attempted: true);
          } catch (_) {
            if (!ref.mounted || generation != _generation) return;
            state = BlindBoxState(
              mood: mood,
              pick: state.pick,
              attempted: true,
              error: 'The box could not be opened. Try again.',
            );
          }
        })().whenComplete(() {
          if (identical(_activePick, operation)) _activePick = null;
        });
    _activePick = operation;
    return operation;
  }
}
