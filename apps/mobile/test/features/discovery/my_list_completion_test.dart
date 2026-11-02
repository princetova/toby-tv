import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/catalogue/application/catalogue_controller.dart';
import 'package:toby_tv/features/catalogue/domain/catalogue_models.dart';
import 'package:toby_tv/features/catalogue/presentation/movie_details_screen.dart';
import 'package:toby_tv/features/catalogue/presentation/series_details_screen.dart';
import 'package:toby_tv/features/discovery/application/discovery_controller.dart';
import 'package:toby_tv/features/discovery/domain/discovery_models.dart';
import 'package:toby_tv/features/discovery/presentation/my_list_screen.dart';

import '../catalogue/catalogue_test_repository.dart';
import 'discovery_test_repository.dart';

void main() {
  test(
    'details membership persists and synchronizes active presentations',
    () async {
      final repository = _MembershipRepository();
      final first = _container(repository);
      addTearDown(first.dispose);
      await Future.wait([
        first.read(homeDiscoveryProvider.future),
        first.read(myListControllerProvider.future),
      ]);
      final membership = myListMembershipProvider(testDiscoveryMovie.id);
      final subscription = first.listen(membership, (_, _) {});
      addTearDown(subscription.close);
      expect(await first.read(membership.future), isFalse);

      await first.read(membership.notifier).toggle(testDiscoveryMovie);

      expect(first.read(membership).value, isTrue);
      expect(
        first
            .read(homeDiscoveryProvider)
            .requireValue
            .containsInMyList(testDiscoveryMovie.id),
        isTrue,
      );
      expect(
        first
            .read(myListControllerProvider)
            .requireValue
            .items
            .map((item) => item.title.id),
        contains(testDiscoveryMovie.id),
      );

      final restarted = _container(repository);
      addTearDown(restarted.dispose);
      final restartedSubscription = restarted.listen(membership, (_, _) {});
      addTearDown(restartedSubscription.close);
      expect(await restarted.read(membership.future), isTrue);
      expect(
        (await restarted.read(
          myListControllerProvider.future,
        )).items.map((item) => item.title.id),
        contains(testDiscoveryMovie.id),
      );

      await restarted.read(membership.notifier).toggle(testDiscoveryMovie);
      expect(restarted.read(membership).value, isFalse);

      final afterRemoval = _container(repository);
      addTearDown(afterRemoval.dispose);
      final afterRemovalSubscription = afterRemoval.listen(
        membership,
        (_, _) {},
      );
      addTearDown(afterRemovalSubscription.close);
      expect(await afterRemoval.read(membership.future), isFalse);
      expect(
        (await afterRemoval.read(myListControllerProvider.future)).items,
        isEmpty,
      );
    },
  );

  test('rapid duplicate detail Add shares one server mutation', () async {
    final gate = Completer<void>();
    final repository = _MembershipRepository()..myListMutationGate = gate;
    final container = _container(repository);
    addTearDown(container.dispose);
    final provider = myListMembershipProvider(testDiscoveryMovie.id);
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    await container.read(provider.future);
    final controller = container.read(provider.notifier);

    final first = controller.toggle(testDiscoveryMovie);
    final second = controller.toggle(testDiscoveryMovie);

    expect(identical(first, second), isTrue);
    expect(repository.addMyListCalls, 1);
    gate.complete();
    await Future.wait([first, second]);
    expect(repository.savedIds, {testDiscoveryMovie.id});
    expect(repository.addMyListCalls, 1);
  });

  test('failed detail mutation preserves confirmed membership', () async {
    final repository = _MembershipRepository()..failMyListMutation = true;
    final container = _container(repository);
    addTearDown(container.dispose);
    final provider = myListMembershipProvider(testDiscoveryMovie.id);
    final subscription = container.listen(provider, (_, _) {});
    addTearDown(subscription.close);
    expect(await container.read(provider.future), isFalse);

    await expectLater(
      container.read(provider.notifier).toggle(testDiscoveryMovie),
      throwsStateError,
    );

    expect(container.read(provider).value, isFalse);
    expect(repository.savedIds, isEmpty);
  });

  test(
    'load more preserves content and removes duplicate page entries',
    () async {
      final repository = _PagedMyListRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      final initial = await container.read(myListControllerProvider.future);
      expect(initial.items.map((item) => item.title.id), [
        testDiscoveryMovie.id,
      ]);

      final loadMore = container
          .read(myListControllerProvider.notifier)
          .loadMore();
      await Future<void>.delayed(Duration.zero);
      final loading = container.read(myListControllerProvider).requireValue;
      expect(loading.items.map((item) => item.title.id), [
        testDiscoveryMovie.id,
      ]);
      expect(loading.isLoadingMore, isTrue);

      repository.secondPageGate.complete();
      await loadMore;
      final loaded = container.read(myListControllerProvider).requireValue;
      expect(loaded.items.map((item) => item.title.id), [
        testDiscoveryMovie.id,
        testDiscoverySeries.id,
      ]);
      expect(loaded.isLoadingMore, isFalse);
      expect(loaded.nextCursor, isNull);
      expect(repository.myListRequestCalls, 2);
    },
  );

  testWidgets('empty and network error states remain distinct', (tester) async {
    final empty = _MembershipRepository();
    await tester.pumpWidget(_app(empty, MyListScreen(onExplore: () {})));
    await tester.pumpAndSettle();
    expect(find.text('Your list is empty'), findsOneWidget);
    expect(find.text('My List is offline'), findsNothing);

    final offline = _MembershipRepository()..failMyList = true;
    await tester.pumpWidget(_app(offline, MyListScreen(onExplore: () {})));
    await tester.pumpAndSettle();
    expect(find.text('My List is offline'), findsOneWidget);
    expect(find.text('Your list is empty'), findsNothing);
  });

  testWidgets('failed card removal preserves the item and reports failure', (
    tester,
  ) async {
    final repository = _MembershipRepository()
      ..savedIds.add(testDiscoveryMovie.id)
      ..failMyListMutation = true;
    await tester.pumpWidget(_app(repository, MyListScreen(onExplore: () {})));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Remove Big Buck Bunny'));
    await tester.pumpAndSettle();

    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(find.text('Couldn’t update My List. Try again.'), findsOneWidget);
    expect(repository.savedIds, {testDiscoveryMovie.id});
  });

  testWidgets('My List opens movie metadata before detail refresh completes', (
    tester,
  ) async {
    final repository = _MembershipRepository()
      ..savedIds.add(testDiscoveryMovie.id);
    final detailsGate = Completer<void>();
    final catalogue = FakeCatalogueRepository(
      items: const [testDiscoveryMovie],
      movieGate: detailsGate,
    );
    await tester.pumpWidget(
      _app(repository, MyListScreen(onExplore: () {}), catalogue: catalogue),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('discovery-title-big-buck-bunny')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(MovieDetailsScreen), findsOneWidget);
    expect(find.text('Big Buck Bunny'), findsWidgets);
    expect(find.text('An open animated short.'), findsOneWidget);
    expect(find.text('Checking availability…'), findsOneWidget);

    detailsGate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('movie and series details expose server-backed membership', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final movieRepository = _MembershipRepository();
    await tester.pumpWidget(
      _app(
        movieRepository,
        MovieDetailsScreen(
          slug: testDiscoveryMovie.slug,
          initialTitle: testDiscoveryMovie,
          discoveryRepository: movieRepository,
        ),
        catalogue: FakeCatalogueRepository(items: const [testDiscoveryMovie]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add to My List'), findsOneWidget);
    await tester.tap(find.text('Add to My List'));
    await tester.pumpAndSettle();
    expect(find.text('In My List'), findsOneWidget);

    final seriesRepository = _MembershipRepository(
      titles: const [atlasStation],
    );
    await tester.pumpWidget(
      _app(
        seriesRepository,
        SeriesDetailsScreen(
          slug: atlasStation.slug,
          myListRepository: seriesRepository,
        ),
        catalogue: FakeCatalogueRepository(items: const [atlasStation]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add to My List'), findsOneWidget);
  });
}

ProviderContainer _container(FakeDiscoveryRepository repository) =>
    ProviderContainer(
      overrides: [discoveryRepositoryProvider.overrideWithValue(repository)],
    );

Widget _app(
  FakeDiscoveryRepository repository,
  Widget home, {
  FakeCatalogueRepository? catalogue,
}) => ProviderScope(
  key: UniqueKey(),
  overrides: [
    homeDiscoveryOwnerProvider.overrideWithValue('test-account'),
    discoveryRepositoryProvider.overrideWithValue(repository),
    if (catalogue != null)
      catalogueRepositoryProvider.overrideWithValue(catalogue),
  ],
  child: MaterialApp(
    theme: AppTheme.dark,
    home: Scaffold(body: home),
  ),
);

class _MembershipRepository extends FakeDiscoveryRepository {
  _MembershipRepository({super.titles});

  int membershipCalls = 0;

  @override
  Future<bool> isInMyList(String titleId) async {
    membershipCalls++;
    return super.isInMyList(titleId);
  }
}

class _PagedMyListRepository extends FakeDiscoveryRepository {
  final secondPageGate = Completer<void>();

  @override
  Future<DiscoveryPage<MyListItem>> myList({
    String? cursor,
    int limit = 20,
  }) async {
    myListRequestCalls++;
    if (cursor == null) {
      return DiscoveryPage(
        items: [_item('saved-movie', testDiscoveryMovie, minute: 2)],
        nextCursor: 'page-2',
      );
    }
    await secondPageGate.future;
    return DiscoveryPage(
      items: [
        _item('saved-movie', testDiscoveryMovie, minute: 2),
        _item('saved-series', testDiscoverySeries, minute: 1),
      ],
    );
  }
}

MyListItem _item(String id, CatalogueTitle title, {required int minute}) =>
    MyListItem(
      id: id,
      addedAt: DateTime.utc(2026, 9, 1, 12, minute),
      title: title,
    );
