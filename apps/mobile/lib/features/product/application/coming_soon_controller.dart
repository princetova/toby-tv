import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../data/coming_soon_repository.dart';
import '../domain/coming_soon_models.dart';

export '../domain/coming_soon_models.dart';

final comingSoonRepositoryProvider = Provider<ComingSoonRepository>(
  (ref) => HttpComingSoonRepository(
    ref.watch(authApiClientProvider),
    ref.watch(firebaseAuthGatewayProvider),
  ),
);

class ComingSoonState {
  const ComingSoonState({required this.titles, required this.reminders});

  final List<UpcomingTitle> titles;
  final Set<String> reminders;
}

final comingSoonProvider = AsyncNotifierProvider.autoDispose
    .family<ComingSoonController, ComingSoonState, String>(
      ComingSoonController.new,
    );

class ComingSoonController extends AsyncNotifier<ComingSoonState> {
  ComingSoonController(this.ownerKey);

  final String ownerKey;
  late ComingSoonRepository _repository;
  final Map<String, Future<void>> _activeMutations = {};

  @override
  Future<ComingSoonState> build() async {
    _repository = ref.read(comingSoonRepositoryProvider);
    final titles = await _repository.load();
    return ComingSoonState(
      titles: titles,
      reminders: {
        for (final title in titles)
          if (title.reminded) title.id,
      },
    );
  }

  Future<void> retry() async {
    ref.invalidateSelf();
  }

  Future<void> setReminder(String id, bool enabled) {
    final active = _activeMutations[id];
    if (active != null) return active;
    final current = state.value;
    if (current == null || !current.titles.any((title) => title.id == id)) {
      return Future.value();
    }
    final previous = current.reminders;
    final optimistic = {...previous};
    enabled ? optimistic.add(id) : optimistic.remove(id);
    state = AsyncData(
      ComingSoonState(titles: current.titles, reminders: optimistic),
    );
    late final Future<void> operation;
    operation = _saveReminder(id, enabled, previous).whenComplete(() {
      if (identical(_activeMutations[id], operation)) {
        _activeMutations.remove(id);
      }
    });
    _activeMutations[id] = operation;
    return operation;
  }

  Future<void> _saveReminder(
    String id,
    bool enabled,
    Set<String> previous,
  ) async {
    try {
      final saved = await _repository.setReminder(id, enabled);
      final latest = state.value;
      if (latest == null) return;
      final reminders = {...latest.reminders};
      saved ? reminders.add(id) : reminders.remove(id);
      state = AsyncData(
        ComingSoonState(titles: latest.titles, reminders: reminders),
      );
    } catch (error, stackTrace) {
      final latest = state.value;
      if (latest != null) {
        state = AsyncData(
          ComingSoonState(titles: latest.titles, reminders: previous),
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
  }
}
