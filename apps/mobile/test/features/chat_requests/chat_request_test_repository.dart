import 'package:toby_tv/features/chat_requests/data/chat_request_repository.dart';
import 'package:toby_tv/features/chat_requests/domain/chat_request_models.dart';

class FakeChatRequests implements ChatRequestRepository {
  int lookups = 0, mutations = 0, pages = 0;
  Future<ChatRelationship> Function(String)? onRelationship;
  Future<ChatRelationship> Function(String, ChatRequestAction, String?)?
  onMutation;
  Future<IncomingChatPage> Function(String?)? onPage;
  @override
  Future<ChatRelationship> relationship(String id) async {
    lookups++;
    return onRelationship?.call(id) ?? relation(id, RelationshipKind.none);
  }

  @override
  Future<ChatRelationship> mutate(
    String id,
    ChatRequestAction action, {
    String? requestId,
  }) async {
    mutations++;
    return onMutation?.call(id, action, requestId) ??
        relation(id, switch (action) {
          ChatRequestAction.send => RelationshipKind.outgoingPending,
          ChatRequestAction.accept => RelationshipKind.connected,
          _ => RelationshipKind.none,
        });
  }

  @override
  Future<IncomingChatPage> incoming({String? cursor}) async {
    pages++;
    return onPage?.call(cursor) ?? const IncomingChatPage(items: []);
  }
}

ChatRelationship relation(String id, RelationshipKind kind) => ChatRelationship(
  publicProfileId: id,
  kind: kind,
  requestId:
      kind == RelationshipKind.incomingPending ||
          kind == RelationshipKind.outgoingPending
      ? 'request-$id'
      : null,
);
IncomingChatRequest incoming(String id) => IncomingChatRequest(
  requestId: 'request-$id',
  publicProfileId: id,
  displayName: 'Viewer $id',
);
