import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/micro_reviews/application/micro_review_controller.dart';
import 'package:toby_tv/features/micro_reviews/data/micro_review_repository.dart';
import 'package:toby_tv/features/micro_reviews/domain/micro_review_models.dart';
import 'package:toby_tv/features/micro_reviews/presentation/admin_micro_review_tags_screen.dart';
import 'package:toby_tv/features/micro_reviews/presentation/movie_micro_review_section.dart';

const tags = [
  MicroReviewTag(
    id: 'tag-1',
    emoji: '🍿',
    label: 'Absolute Cinema',
    enabled: true,
    displayOrder: 10,
  ),
  MicroReviewTag(
    id: 'tag-2',
    emoji: '🔥',
    label: 'Peak',
    enabled: true,
    displayOrder: 20,
  ),
  MicroReviewTag(
    id: 'tag-3',
    emoji: '😭',
    label: 'Bring Tissues',
    enabled: true,
    displayOrder: 30,
  ),
  MicroReviewTag(
    id: 'tag-4',
    emoji: '🎬',
    label: 'Great Cinematography',
    enabled: true,
    displayOrder: 40,
  ),
];

MovieMicroReviewSummary makeSummary({
  bool eligible = true,
  int reviewers = 0,
  bool percentages = false,
  Set<String> selected = const {},
  List<MicroReviewAggregate> top = const [],
}) => MovieMicroReviewSummary(
  reviewerCount: reviewers,
  showPercentages: percentages,
  eligible: eligible,
  activeTags: tags,
  selectedTagIds: selected,
  topTags: top,
);

class FakeMicroReviewRepository implements MicroReviewRepository {
  FakeMicroReviewRepository(this.value);

  MovieMicroReviewSummary value;
  int summaryCalls = 0;
  int replaceCalls = 0;
  int episodeSummaryCalls = 0;
  int episodeReplaceCalls = 0;
  bool failReplace = false;

  @override
  Future<MovieMicroReviewSummary> summary(String titleId) async {
    summaryCalls++;
    return value;
  }

  @override
  Future<MovieMicroReviewSummary> replace(
    String titleId,
    Set<String> tagIds,
  ) async {
    replaceCalls++;
    if (failReplace) {
      throw const AuthApiException(
        code: 'NETWORK_ERROR',
        message: 'Could not save your vibe.',
      );
    }
    value = makeSummary(
      selected: {...tagIds},
      reviewers: tagIds.isEmpty ? 0 : 1,
    );
    return value;
  }

  @override
  Future<MovieMicroReviewSummary> episodeSummary(String episodeId) async {
    episodeSummaryCalls++;
    return value;
  }

  @override
  Future<MovieMicroReviewSummary> replaceEpisode(
    String episodeId,
    Set<String> tagIds,
  ) async {
    episodeReplaceCalls++;
    value = makeSummary(
      selected: {...tagIds},
      reviewers: tagIds.isEmpty ? 0 : 1,
    );
    return value;
  }

  @override
  Future<List<MicroReviewTag>> adminTags() async => [
    ...tags,
    const MicroReviewTag(
      id: 'disabled',
      emoji: '😴',
      label: 'Slow Burn',
      enabled: false,
      displayOrder: 90,
    ),
  ];

  @override
  Future<MicroReviewTag> createTag({
    required String emoji,
    required String label,
    required int displayOrder,
  }) async => MicroReviewTag(
    id: 'created',
    emoji: emoji,
    label: label,
    enabled: true,
    displayOrder: displayOrder,
  );

  @override
  Future<MicroReviewTag> updateTag(
    String tagId, {
    required String emoji,
    required String label,
    required int displayOrder,
    required bool enabled,
  }) async => MicroReviewTag(
    id: tagId,
    emoji: emoji,
    label: label,
    enabled: enabled,
    displayOrder: displayOrder,
  );
}

class SequenceMicroReviewRepository extends FakeMicroReviewRepository {
  SequenceMicroReviewRepository(this.values) : super(values.first);

  final List<MovieMicroReviewSummary> values;

  @override
  Future<MovieMicroReviewSummary> summary(String titleId) async {
    final index = summaryCalls++;
    return values[index < values.length ? index : values.length - 1];
  }
}

final testOwnerProvider = NotifierProvider<TestOwner, String?>(TestOwner.new);

class TestOwner extends Notifier<String?> {
  @override
  String? build() => 'account-a:profile-a';

  void switchTo(String owner) => state = owner;
}

Widget app(
  Widget child,
  FakeMicroReviewRepository repository, {
  TextScaler textScaler = TextScaler.noScaling,
}) => ProviderScope(
  overrides: [
    microReviewRepositoryProvider.overrideWithValue(repository),
    microReviewOwnerProvider.overrideWithValue('account-a:profile-a'),
  ],
  child: MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: textScaler),
      child: Scaffold(body: child),
    ),
  ),
);

void main() {
  testWidgets('shows truthful empty state without fabricated percentages', (
    tester,
  ) async {
    final repository = FakeMicroReviewRepository(makeSummary());
    await tester.pumpWidget(
      app(const MovieMicroReviewSection(titleId: 'movie-a'), repository),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No reactions yet.'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
  });

  testWidgets('micro-reviews remain usable at 320px and 200 percent text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = FakeMicroReviewRepository(
      makeSummary(selected: const {'tag-1'}),
    );

    await tester.pumpWidget(
      app(
        const SingleChildScrollView(
          child: MovieMicroReviewSection(titleId: 'movie-a'),
        ),
        repository,
        textScaler: const TextScaler.linear(2),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('VIEWER VIBES'), findsOneWidget);
    expect(find.byKey(const ValueKey('share-micro-review')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows aggregate percentage only for sufficient sample', (
    tester,
  ) async {
    final repository = FakeMicroReviewRepository(
      makeSummary(
        reviewers: 4,
        percentages: true,
        top: const [
          MicroReviewAggregate(
            id: 'tag-1',
            emoji: '🍿',
            label: 'Absolute Cinema',
            enabled: true,
            displayOrder: 10,
            voteCount: 3,
            percentage: 75,
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      app(const MovieMicroReviewSection(titleId: 'movie-a'), repository),
    );
    await tester.pumpAndSettle();
    expect(find.text('75%'), findsOneWidget);
  });

  testWidgets('picker restores selection and rejects a fourth tag', (
    tester,
  ) async {
    final repository = FakeMicroReviewRepository(
      makeSummary(selected: const {'tag-1'}),
    );
    await tester.pumpWidget(
      app(const MovieMicroReviewSection(titleId: 'movie-a'), repository),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('share-micro-review')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilterChip>(
            find.byKey(const ValueKey('micro-review-tag-tag-1')),
          )
          .selected,
      isTrue,
    );
    await tester.tap(find.textContaining('Peak'));
    await tester.tap(find.textContaining('Bring Tissues'));
    await tester.tap(find.textContaining('Great Cinematography'));
    await tester.pump();
    expect(find.text('You can choose up to 3 tags.'), findsOneWidget);
  });

  testWidgets('confirmed replacement updates locally exactly once', (
    tester,
  ) async {
    final repository = FakeMicroReviewRepository(makeSummary());
    await tester.pumpWidget(
      app(const MovieMicroReviewSection(titleId: 'movie-a'), repository),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('share-micro-review')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Absolute Cinema').last);
    await tester.tap(find.byKey(const ValueKey('submit-micro-review')));
    await tester.pumpAndSettle();
    expect(repository.replaceCalls, 1);
    expect(find.textContaining('✓ 🍿 Absolute Cinema'), findsOneWidget);
    expect(repository.summaryCalls, 1);
  });

  testWidgets('failed replacement keeps picker selection available to retry', (
    tester,
  ) async {
    final repository = FakeMicroReviewRepository(makeSummary())
      ..failReplace = true;
    await tester.pumpWidget(
      app(const MovieMicroReviewSection(titleId: 'movie-a'), repository),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('share-micro-review')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Absolute Cinema').last);
    await tester.tap(find.byKey(const ValueKey('submit-micro-review')));
    await tester.pumpAndSettle();
    expect(find.text('Could not save your vibe.'), findsOneWidget);
    expect(
      tester
          .widget<FilterChip>(
            find.byKey(const ValueKey('micro-review-tag-tag-1')),
          )
          .selected,
      isTrue,
    );
  });

  testWidgets('ineligible viewer gets eligibility feedback without picker', (
    tester,
  ) async {
    final repository = FakeMicroReviewRepository(makeSummary(eligible: false));
    await tester.pumpWidget(
      app(const MovieMicroReviewSection(titleId: 'movie-a'), repository),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('share-micro-review')));
    await tester.pump();
    expect(find.textContaining('Watch at least 10 minutes'), findsOneWidget);
    expect(find.text('What did you think?'), findsNothing);
  });

  testWidgets('episode section uses its own summary and selection route', (
    tester,
  ) async {
    final repository = FakeMicroReviewRepository(makeSummary());
    await tester.pumpWidget(
      app(
        const EpisodeMicroReviewSection(episodeId: 'episode-one'),
        repository,
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.episodeSummaryCalls, 1);
    expect(repository.summaryCalls, 0);

    await tester.tap(find.byKey(const ValueKey('share-micro-review')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Absolute Cinema').last);
    await tester.tap(find.byKey(const ValueKey('submit-micro-review')));
    await tester.pumpAndSettle();
    expect(repository.episodeReplaceCalls, 1);
    expect(repository.replaceCalls, 0);
  });

  testWidgets('admin vocabulary includes disabled historical definitions', (
    tester,
  ) async {
    final repository = FakeMicroReviewRepository(makeSummary());
    await tester.pumpWidget(
      app(const AdminMicroReviewTagsScreen(), repository),
    );
    await tester.pumpAndSettle();
    expect(find.text('Slow Burn'), findsOneWidget);
    expect(find.textContaining('Disabled'), findsOneWidget);
    expect(find.text('Micro-Review Tags'), findsOneWidget);
  });

  testWidgets('profile switch immediately replaces owner-keyed state', (
    tester,
  ) async {
    final repository = SequenceMicroReviewRepository([
      makeSummary(selected: const {'tag-1'}),
      makeSummary(selected: const {'tag-2'}),
    ]);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          microReviewRepositoryProvider.overrideWithValue(repository),
          microReviewOwnerProvider.overrideWith(
            (ref) => ref.watch(testOwnerProvider),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: MovieMicroReviewSection(titleId: 'movie-a')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('✓ 🍿 Absolute Cinema'), findsOneWidget);
    tester
        .container()
        .read(testOwnerProvider.notifier)
        .switchTo('account-b:profile-b');
    await tester.pump();
    expect(find.textContaining('✓ 🍿 Absolute Cinema'), findsNothing);
    expect(find.byKey(const ValueKey('micro-review-loading')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.textContaining('✓ 🔥 Peak'), findsOneWidget);
  });
}
