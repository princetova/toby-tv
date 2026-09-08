import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toby_tv/app/theme/app_theme.dart';
import 'package:toby_tv/features/chat_requests/application/chat_request_controller.dart';
import 'package:toby_tv/features/chat_requests/domain/chat_request_models.dart';
import 'package:toby_tv/features/chat_requests/presentation/chat_requests_screen.dart';
import 'package:toby_tv/features/profile/application/public_profile_controller.dart';
import 'package:toby_tv/features/profile/data/public_profile_repository.dart';
import 'package:toby_tv/features/profile/domain/public_profile.dart';
import 'package:toby_tv/features/profile/presentation/public_profile_screen.dart';
import 'package:toby_tv/features/profile/presentation/more_sheet.dart';
import 'package:toby_tv/features/profile_blocks/application/profile_block_controller.dart';
import 'chat_request_test_repository.dart';

class Profiles implements PublicProfileRepository {
  Profiles({this.self = false});
  final bool self;
  @override
  Future<PublicProfile> get(String id) async => PublicProfile(
    publicProfileId: id,
    displayName: 'Viewer $id',
    isViewer: self,
  );
}

Future<void> pump(
  WidgetTester tester,
  FakeChatRequests repository,
  Widget home, {
  bool self = false,
}) => tester.pumpWidget(
  ProviderScope(
    overrides: [
      chatRequestsOwnerProvider.overrideWithValue('fixture-owner'),
      chatRequestRepositoryProvider.overrideWithValue(repository),
      publicProfileRepositoryProvider.overrideWithValue(Profiles(self: self)),
      profileBlocksOwnerProvider.overrideWithValue(null),
    ],
    child: MaterialApp(theme: AppTheme.dark, home: home),
  ),
);

void main() {
  testWidgets(
    'profile loads independently; Send waits for confirmation; Cancel works',
    (tester) async {
      final repository = FakeChatRequests(),
          lookup = Completer<ChatRelationship>(),
          sent = Completer<ChatRelationship>();
      repository.onRelationship = (_) => lookup.future;
      repository.onMutation = (_, action, _) async =>
          action == ChatRequestAction.send
          ? sent.future
          : relation('b', RelationshipKind.none);
      await pump(
        tester,
        repository,
        const PublicProfileScreen(publicProfileId: 'b'),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Viewer b'), findsWidgets);
      expect(find.text('Send Chat Request'), findsNothing);
      lookup.complete(relation('b', RelationshipKind.none));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send Chat Request'));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('chat-relationship-pending')),
        findsOneWidget,
      );
      expect(find.text('Request pending'), findsNothing);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Send Chat Request'),
            )
            .onPressed,
        isNull,
      );
      sent.complete(relation('b', RelationshipKind.outgoingPending));
      await tester.pumpAndSettle();
      expect(find.text('Request pending'), findsOneWidget);
      expect(repository.mutations, 1);
      await tester.tap(find.text('Cancel Request'));
      await tester.pumpAndSettle();
      expect(find.text('Send Chat Request'), findsOneWidget);
    },
  );
  testWidgets('failed Send leaves stranger action usable and shows error', (
    tester,
  ) async {
    final repository = FakeChatRequests()
      ..onMutation = (_, _, _) async => throw StateError('offline');
    await pump(
      tester,
      repository,
      const PublicProfileScreen(publicProfileId: 'b'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send Chat Request'));
    await tester.pumpAndSettle();
    expect(find.text('Send Chat Request'), findsOneWidget);
    expect(find.text('Request pending'), findsNothing);
    expect(find.textContaining('Check your connection'), findsOneWidget);
  });
  testWidgets('self profile has no social CTA and no relationship request', (
    tester,
  ) async {
    final repository = FakeChatRequests();
    await pump(
      tester,
      repository,
      const PublicProfileScreen(publicProfileId: 'a'),
      self: true,
    );
    await tester.pumpAndSettle();
    expect(find.text('This is you'), findsOneWidget);
    expect(find.text('Send Chat Request'), findsNothing);
    expect(repository.lookups, 0);
  });
  for (final action in [ChatRequestAction.accept, ChatRequestAction.decline]) {
    testWidgets('incoming profile $action updates authoritative state', (
      tester,
    ) async {
      final repository = FakeChatRequests()
        ..onRelationship = (id) async =>
            relation(id, RelationshipKind.incomingPending);
      await pump(
        tester,
        repository,
        const PublicProfileScreen(publicProfileId: 'b'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Wants to connect'), findsOneWidget);
      await tester.tap(
        find.text(action == ChatRequestAction.accept ? 'Accept' : 'Decline'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          action == ChatRequestAction.accept
              ? 'Connected'
              : 'Send Chat Request',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Message'),
        action == ChatRequestAction.accept ? findsOneWidget : findsNothing,
      );
      expect(repository.mutations, 1);
    });
  }
  testWidgets(
    'incoming pagination, profile navigation and Back preserve list',
    (tester) async {
      final repository = FakeChatRequests()
        ..onPage = (cursor) async => cursor == null
            ? IncomingChatPage(items: [incoming('b')], nextCursor: 'next')
            : IncomingChatPage(items: [incoming('b'), incoming('c')]);
      await pump(tester, repository, const ChatRequestsScreen());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('request-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('request-c')), findsOneWidget);
      await tester.tap(find.text('Viewer b'));
      await tester.pumpAndSettle();
      expect(find.text('Viewer Profile'), findsOneWidget);
      expect(repository.lookups, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('request-c')), findsOneWidget);
      expect(repository.pages, 2);
      await tester.tap(find.text('Accept').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('request-b')), findsNothing);
      expect(repository.pages, 2);
    },
  );
  testWidgets('empty and error states are distinct; Retry recovers', (
    tester,
  ) async {
    final repository = FakeChatRequests()
      ..onPage = (_) async => throw StateError('offline');
    await pump(tester, repository, const ChatRequestsScreen());
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('No pending chat requests.'), findsNothing);
    repository.onPage = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No pending chat requests.'), findsOneWidget);
  });
  testWidgets('More exposes Requests without eager incoming lookup', (
    tester,
  ) async {
    final repository = FakeChatRequests();
    await pump(tester, repository, const Scaffold(body: MoreSheet()));
    await tester.pumpAndSettle();
    expect(find.text('Chat Requests'), findsOneWidget);
    expect(find.text('Blocked Viewers'), findsOneWidget);
    expect(repository.pages, 0);
    expect(repository.lookups, 0);
  });
  testWidgets('closing during a pending mutation is safe', (tester) async {
    final gate = Completer<ChatRelationship>();
    final repository = FakeChatRequests()
      ..onMutation = (_, _, _) => gate.future;
    await pump(
      tester,
      repository,
      const PublicProfileScreen(publicProfileId: 'b'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send Chat Request'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    gate.complete(relation('b', RelationshipKind.outgoingPending));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
