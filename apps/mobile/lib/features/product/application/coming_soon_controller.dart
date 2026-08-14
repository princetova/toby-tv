import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_preferences.dart';

class UpcomingTitle {
  const UpcomingTitle({
    required this.id,
    required this.title,
    required this.status,
    required this.releaseLabel,
    required this.summary,
  });

  final String id;
  final String title;
  final String status;
  final String releaseLabel;
  final String summary;
}

abstract interface class UpcomingTitleSource {
  Future<List<UpcomingTitle>> load();
}

class DevelopmentUpcomingTitleSource implements UpcomingTitleSource {
  @override
  Future<List<UpcomingTitle>> load() async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    return const [
      UpcomingTitle(
        id: 'signal-at-dawn',
        title: 'Signal at Dawn',
        status: 'In review',
        releaseLabel: 'Date to be confirmed',
        summary:
            'A fictional TOBY TV development title awaiting publication approval.',
      ),
      UpcomingTitle(
        id: 'north-of-silence',
        title: 'North of Silence',
        status: 'Planned',
        releaseLabel: 'Coming later',
        summary:
            'A neutral catalogue preview with no commercial artwork attached.',
      ),
    ];
  }
}

final upcomingTitleSourceProvider = Provider<UpcomingTitleSource>(
  (_) => DevelopmentUpcomingTitleSource(),
);

class ComingSoonState {
  const ComingSoonState({required this.titles, required this.reminders});
  final List<UpcomingTitle> titles;
  final Set<String> reminders;
}

final comingSoonProvider =
    AsyncNotifierProvider<ComingSoonController, ComingSoonState>(
      ComingSoonController.new,
    );

class ComingSoonController extends AsyncNotifier<ComingSoonState> {
  static const _reminderKey = 'comingSoon.reminders';

  @override
  Future<ComingSoonState> build() async {
    final results = await Future.wait([
      ref.read(upcomingTitleSourceProvider).load(),
      ref.read(localPreferenceStoreProvider).getStringSet(_reminderKey),
    ]);
    return ComingSoonState(
      titles: results[0] as List<UpcomingTitle>,
      reminders: results[1] as Set<String>,
    );
  }

  Future<void> retry() async => ref.invalidateSelf();

  Future<void> setReminder(String id, bool enabled) async {
    final current = state.value;
    if (current == null) return;
    final reminders = {...current.reminders};
    enabled ? reminders.add(id) : reminders.remove(id);
    state = AsyncData(
      ComingSoonState(titles: current.titles, reminders: reminders),
    );
    await ref
        .read(localPreferenceStoreProvider)
        .setStringSet(_reminderKey, reminders);
  }
}
