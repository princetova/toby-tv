enum RelationshipKind {
  self,
  none,
  outgoingPending,
  incomingPending,
  connected,
  restricted,
}

enum ChatRequestAction { send, accept, decline, cancel }

class ChatRelationship {
  const ChatRelationship({
    required this.publicProfileId,
    required this.kind,
    this.requestId,
  });
  final String publicProfileId;
  final RelationshipKind kind;
  final String? requestId;
  factory ChatRelationship.fromJson(Map<String, dynamic> json) =>
      ChatRelationship(
        publicProfileId: json['publicProfileId'] as String,
        kind: switch (json['state']) {
          'SELF' => RelationshipKind.self,
          'NONE' => RelationshipKind.none,
          'OUTGOING_PENDING' => RelationshipKind.outgoingPending,
          'INCOMING_PENDING' => RelationshipKind.incomingPending,
          'CONNECTED' => RelationshipKind.connected,
          'RESTRICTED' => RelationshipKind.restricted,
          _ => throw const FormatException('Invalid relationship state.'),
        },
        requestId: json['requestId'] as String?,
      );
}

class IncomingChatRequest {
  const IncomingChatRequest({
    required this.requestId,
    required this.publicProfileId,
    required this.displayName,
    this.avatarRef,
  });
  final String requestId;
  final String publicProfileId;
  final String displayName;
  final String? avatarRef;
  factory IncomingChatRequest.fromJson(Map<String, dynamic> json) {
    final sender = json['sender'] as Map<String, dynamic>;
    return IncomingChatRequest(
      requestId: json['requestId'] as String,
      publicProfileId: sender['publicProfileId'] as String,
      displayName: sender['displayName'] as String,
      avatarRef: sender['avatarRef'] as String?,
    );
  }
}

class IncomingChatPage {
  const IncomingChatPage({required this.items, this.nextCursor});
  final List<IncomingChatRequest> items;
  final String? nextCursor;
  factory IncomingChatPage.fromJson(Map<String, dynamic> json) =>
      IncomingChatPage(
        items: (json['items'] as List)
            .map(
              (item) =>
                  IncomingChatRequest.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
        nextCursor: json['nextCursor'] as String?,
      );
}
