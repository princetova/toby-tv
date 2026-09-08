import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/chat_requests/application/chat_request_controller.dart';
import 'package:toby_tv/features/chat_requests/domain/chat_request_models.dart';
import 'chat_request_test_repository.dart';

void main() {
  late FakeChatRequests repository;
  late ProviderContainer container;
  late ChatRequestsController controller;
  setUp(() {
    repository = FakeChatRequests();
    container = ProviderContainer(
      overrides: [
        chatRequestsOwnerProvider.overrideWithValue('owner-a'),
        chatRequestRepositoryProvider.overrideWithValue(repository),
      ],
    );
    container.listen(chatRequestsProvider, (_, _) {});
    controller = container.read(chatRequestsProvider.notifier);
  });
  tearDown(() => container.dispose());
  test(
    'cancel then immediate resend returns pending without duplicate mutation',
    () async {
      await controller.loadRelationship('b');
      await controller.mutate('b', ChatRequestAction.send);
      await controller.mutate('b', ChatRequestAction.cancel);
      expect(
        container.read(chatRequestsProvider).relationships['b']!.value!.kind,
        RelationshipKind.none,
      );
      await Future.wait([
        controller.mutate('b', ChatRequestAction.send),
        controller.mutate('b', ChatRequestAction.send),
      ]);
      expect(repository.mutations, 3);
      expect(
        container.read(chatRequestsProvider).relationships['b']!.value!.kind,
        RelationshipKind.outgoingPending,
      );
    },
  );
  test(
    'declined cooldown has specific feedback, not a connection error',
    () async {
      await controller.loadRelationship('b');
      repository.onMutation = (_, _, _) async => throw const AuthApiException(
        code: 'CHAT_REQUEST_COOLDOWN',
        message: 'Safe',
        statusCode: 429,
      );
      await controller.mutate('b', ChatRequestAction.send);
      expect(
        container.read(chatRequestsProvider).relationships['b']!.error,
        'Please wait before sending another request.',
      );
    },
  );
  test(
    'new refresh wins over older pagination including error flags',
    () async {
      repository.onPage = (_) async =>
          IncomingChatPage(items: [incoming('b')], nextCursor: 'next');
      await controller.refreshIncoming();
      final oldPage = Completer<IncomingChatPage>();
      repository.onPage = (cursor) async => cursor != null
          ? oldPage.future
          : IncomingChatPage(items: [incoming('c')]);
      final more = controller.loadMore();
      await Future<void>.delayed(Duration.zero);
      await controller.refreshIncoming();
      oldPage.complete(IncomingChatPage(items: [incoming('b')]));
      await more;
      final state = container.read(chatRequestsProvider);
      expect(state.incoming!.items.map((item) => item.publicProfileId), ['c']);
      expect(state.error, isNull);
      expect(state.loading, false);
    },
  );
  test('no work until opened; identical lookups deduplicate', () async {
    expect(repository.lookups, 0);
    expect(repository.pages, 0);
    final gate = Completer<ChatRelationship>();
    repository.onRelationship = (_) => gate.future;
    final a = controller.loadRelationship('b'),
        b = controller.loadRelationship('b');
    expect(repository.lookups, 1);
    gate.complete(relation('b', RelationshipKind.none));
    await Future.wait([a, b]);
    expect(
      container.read(chatRequestsProvider).relationships['b']!.value!.kind,
      RelationshipKind.none,
    );
  });
  test('send confirms pending and duplicate taps share one mutation', () async {
    await controller.loadRelationship('b');
    final gate = Completer<ChatRelationship>();
    repository.onMutation = (_, _, _) => gate.future;
    final a = controller.mutate('b', ChatRequestAction.send),
        b = controller.mutate('b', ChatRequestAction.send);
    expect(repository.mutations, 1);
    expect(
      container.read(chatRequestsProvider).relationships['b']!.pending,
      true,
    );
    expect(
      container.read(chatRequestsProvider).relationships['b']!.value!.kind,
      RelationshipKind.none,
    );
    gate.complete(relation('b', RelationshipKind.outgoingPending));
    await Future.wait([a, b]);
    expect(
      container.read(chatRequestsProvider).relationships['b']!.value!.kind,
      RelationshipKind.outgoingPending,
    );
    expect(repository.lookups, 1);
  });
  test('offline failed send remains NONE with error; retry works', () async {
    await controller.loadRelationship('b');
    repository.onMutation = (_, _, _) async => throw StateError('offline');
    await controller.mutate('b', ChatRequestAction.send);
    final view = container.read(chatRequestsProvider).relationships['b']!;
    expect(view.value!.kind, RelationshipKind.none);
    expect(view.error, isNotNull);
    expect(view.pending, false);
    repository.onMutation = null;
    await controller.mutate('b', ChatRequestAction.send);
    expect(
      container.read(chatRequestsProvider).relationships['b']!.value!.kind,
      RelationshipKind.outgoingPending,
    );
  });
  for (final action in [ChatRequestAction.accept, ChatRequestAction.decline]) {
    test(
      '$action merges relationship and removes one incoming item without GET',
      () async {
        repository.onPage = (_) async =>
            IncomingChatPage(items: [incoming('b'), incoming('c')]);
        await controller.refreshIncoming();
        await controller.mutate('b', action, requestId: 'request-b');
        final state = container.read(chatRequestsProvider);
        expect(state.incoming!.items.map((r) => r.publicProfileId), ['c']);
        expect(
          state.relationships['b']!.value!.kind,
          action == ChatRequestAction.accept
              ? RelationshipKind.connected
              : RelationshipKind.none,
        );
        expect(repository.pages, 1);
        expect(repository.lookups, 0);
      },
    );
  }
  test('cancel updates NONE after confirmation', () async {
    repository.onRelationship = (id) async =>
        relation(id, RelationshipKind.outgoingPending);
    await controller.loadRelationship('b');
    await controller.mutate('b', ChatRequestAction.cancel);
    expect(
      container.read(chatRequestsProvider).relationships['b']!.value!.kind,
      RelationshipKind.none,
    );
  });
  test('failed accept preserves incoming card', () async {
    repository.onPage = (_) async => IncomingChatPage(items: [incoming('b')]);
    await controller.refreshIncoming();
    repository.onMutation = (_, _, _) async => throw StateError('offline');
    await controller.mutate(
      'b',
      ChatRequestAction.accept,
      requestId: 'request-b',
    );
    expect(container.read(chatRequestsProvider).incoming!.items, hasLength(1));
    expect(
      container.read(chatRequestsProvider).relationships['b']!.error,
      isNotNull,
    );
  });
  test('stale lookup cannot overwrite confirmed newer mutation', () async {
    final gate = Completer<ChatRelationship>();
    repository.onRelationship = (_) => gate.future;
    final load = controller.loadRelationship('b');
    await controller.mutate('b', ChatRequestAction.send);
    gate.complete(relation('b', RelationshipKind.none));
    await load;
    expect(
      container.read(chatRequestsProvider).relationships['b']!.value!.kind,
      RelationshipKind.outgoingPending,
    );
  });
  test(
    'overlapping pagination deduplicates and retains content; refresh failure retains data',
    () async {
      final gate = Completer<IncomingChatPage>();
      repository.onPage = (cursor) async => cursor == null
          ? IncomingChatPage(items: [incoming('b')], nextCursor: 'next')
          : gate.future;
      await controller.refreshIncoming();
      final first = controller.loadMore(), second = controller.loadMore();
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(chatRequestsProvider).incoming!.items,
        hasLength(1),
      );
      gate.complete(IncomingChatPage(items: [incoming('b'), incoming('c')]));
      await Future.wait([first, second]);
      expect(repository.pages, 2);
      expect(
        container.read(chatRequestsProvider).incoming!.items,
        hasLength(2),
      );
      repository.onPage = (_) async => throw StateError('offline');
      await controller.refreshIncoming();
      expect(
        container.read(chatRequestsProvider).incoming!.items,
        hasLength(2),
      );
      expect(container.read(chatRequestsProvider).error, isNotNull);
    },
  );
  test(
    'late incoming refresh cannot restore a confirmed removed request',
    () async {
      repository.onPage = (_) async => IncomingChatPage(items: [incoming('b')]);
      await controller.refreshIncoming();
      final gate = Completer<IncomingChatPage>();
      repository.onPage = (_) => gate.future;
      final refresh = controller.refreshIncoming();
      await Future<void>.delayed(Duration.zero);
      await controller.mutate(
        'b',
        ChatRequestAction.accept,
        requestId: 'request-b',
      );
      gate.complete(IncomingChatPage(items: [incoming('b')]));
      await refresh;
      expect(container.read(chatRequestsProvider).incoming!.items, isEmpty);
    },
  );
  test('different profiles do not overwrite each other', () async {
    final gate = Completer<ChatRelationship>();
    repository.onRelationship = (id) async =>
        id == 'b' ? gate.future : relation(id, RelationshipKind.connected);
    final first = controller.loadRelationship('b');
    await controller.loadRelationship('c');
    gate.complete(relation('b', RelationshipKind.none));
    await first;
    expect(
      container.read(chatRequestsProvider).relationships['c']!.value!.kind,
      RelationshipKind.connected,
    );
  });
  test(
    'account change clears private incoming state and rejects old completions',
    () async {
      final gate = Completer<ChatRelationship>();
      repository.onRelationship = (_) => gate.future;
      final old = controller.loadRelationship('b');
      container.updateOverrides([
        chatRequestsOwnerProvider.overrideWithValue('owner-c'),
        chatRequestRepositoryProvider.overrideWithValue(repository),
      ]);
      expect(container.read(chatRequestsProvider).relationships, isEmpty);
      gate.complete(relation('b', RelationshipKind.connected));
      await old;
      expect(container.read(chatRequestsProvider).relationships, isEmpty);
    },
  );
  test('signed-out state cannot mutate or load incoming', () async {
    container.updateOverrides([
      chatRequestsOwnerProvider.overrideWithValue(null),
      chatRequestRepositoryProvider.overrideWithValue(repository),
    ]);
    container.read(chatRequestsProvider);
    await controller.mutate('b', ChatRequestAction.send);
    await controller.refreshIncoming();
    expect(repository.mutations, 0);
    expect(repository.pages, 0);
  });
}
