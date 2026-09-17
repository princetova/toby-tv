import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toby_tv/features/auth/data/auth_api_client.dart';
import 'package:toby_tv/features/auth/data/firebase_auth_gateway.dart';
import 'package:toby_tv/features/auth/domain/auth_models.dart';
import 'package:toby_tv/features/messaging/data/message_repository.dart';
import 'package:toby_tv/features/messaging/domain/message_models.dart';
import 'package:toby_tv/features/social_media/domain/social_media_asset.dart';

class _FirebaseFixture implements FirebaseAuthGateway {
  final refreshes = <bool>[];

  @override
  Future<String> getIdToken({bool forceRefresh = false}) async {
    refreshes.add(forceRefresh);
    return forceRefresh ? 'refreshed-fixture-token' : 'current-fixture-token';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('send submits recipient, opaque operation and TEXT only', () async {
    final firebase = _FirebaseFixture();
    final repository = HttpMessageRepository(
      AuthApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/api/v1/messages');
          expect(
            request.headers['authorization'],
            'Bearer current-fixture-token',
          );
          expect(jsonDecode(request.body), {
            'recipientPublicProfileId': 'public-b',
            'clientOperationId': 'operation-v4',
            'type': 'TEXT',
            'body': 'Hello',
          });
          expect(request.body, isNot(contains('sender')));
          return http.Response(
            '{"id":"message-1","type":"TEXT","body":"Hello","createdAt":"2026-09-04T12:00:00.000Z","isMine":true}',
            201,
          );
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );
    expect(
      (await repository.send(
        recipientPublicProfileId: 'public-b',
        clientOperationId: 'operation-v4',
        body: 'Hello',
      )).id,
      'message-1',
    );
    expect(firebase.refreshes, [false]);
  });

  test('media send submits only normalized provider identity', () async {
    final repository = HttpMessageRepository(
      AuthApiClient(
        client: MockClient((request) async {
          expect(jsonDecode(request.body), {
            'recipientPublicProfileId': 'public-b',
            'clientOperationId': 'media-operation-v4',
            'type': 'GIF',
            'media': {'provider': 'TENOR', 'mediaId': 'gif-1'},
          });
          expect(request.body, isNot(contains('mediaRef')));
          expect(request.body, isNot(contains('previewRef')));
          return http.Response(
            '{"id":"message-gif","type":"GIF","body":null,"media":{"type":"GIF","source":"TENOR","mediaId":"gif-1","previewRef":"https://media.tenor.com/gif-1/tiny.gif","mediaRef":"https://media.tenor.com/gif-1/full.gif","width":320,"height":180,"altText":"Reaction"},"createdAt":"2026-09-04T12:00:00.000Z","isMine":true}',
            201,
          );
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FirebaseFixture(),
    );
    final confirmed = await repository.sendMedia(
      recipientPublicProfileId: 'public-b',
      clientOperationId: 'media-operation-v4',
      media: const SocialMediaAsset(
        type: SocialMediaAssetType.gif,
        source: SocialMediaSource.tenor,
        mediaId: 'gif-1',
        previewRef: 'https://malicious.example/preview.gif',
        mediaRef: 'https://malicious.example/full.gif',
        width: 999,
        height: 999,
      ),
    );
    expect(confirmed.type, PrivateMessageType.gif);
    expect(confirmed.media?.mediaRef, contains('media.tenor.com'));
  });

  test(
    'IMAGE send submits only recipient, operation and approved upload ID',
    () async {
      final repository = HttpMessageRepository(
        AuthApiClient(
          client: MockClient((request) async {
            expect(jsonDecode(request.body), {
              'recipientPublicProfileId': 'public-b',
              'clientOperationId': 'image-operation-v4',
              'type': 'IMAGE',
              'imageUploadId': '11111111-1111-4111-8111-111111111111',
            });
            expect(request.body, isNot(contains('mediaRef')));
            expect(request.body, isNot(contains('filePath')));
            expect(request.body, isNot(contains('sender')));
            return http.Response(
              '{"id":"message-image","type":"IMAGE","body":null,"media":null,"image":{"uploadId":"11111111-1111-4111-8111-111111111111","previewRef":"https://cdn.example.test/social/messages/images/photo.png?v=1","mediaRef":"https://cdn.example.test/social/messages/images/photo.png?v=1","width":1200,"height":900,"altText":"Photo"},"createdAt":"2026-09-12T12:00:00.000Z","isMine":true}',
              201,
            );
          }),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FirebaseFixture(),
      );
      final confirmed = await repository.sendImage(
        recipientPublicProfileId: 'public-b',
        clientOperationId: 'image-operation-v4',
        imageUploadId: '11111111-1111-4111-8111-111111111111',
      );
      expect(confirmed.type, PrivateMessageType.image);
      expect(confirmed.previewLabel, 'Photo');
      expect(confirmed.image?.width, 1200);
    },
  );

  test('grouped IMAGE send submits one ordered upload-ID array', () async {
    const firstId = '11111111-1111-4111-8111-111111111111';
    const secondId = '22222222-2222-4222-8222-222222222222';
    final repository = HttpMessageRepository(
      AuthApiClient(
        client: MockClient((request) async {
          expect(jsonDecode(request.body), {
            'recipientPublicProfileId': 'public-b',
            'clientOperationId': 'gallery-operation-v4',
            'type': 'IMAGE',
            'imageUploadIds': [firstId, secondId],
          });
          expect(request.body, isNot(contains('mediaRef')));
          expect(request.body, isNot(contains('filePath')));
          return http.Response(
            '{"id":"message-gallery","type":"IMAGE","body":null,"media":null,"image":{"uploadId":"$firstId","previewRef":"https://cdn.example.test/one.png?v=1","mediaRef":"https://cdn.example.test/one.png?v=1","width":1200,"height":900,"altText":"Photo"},"images":[{"uploadId":"$firstId","previewRef":"https://cdn.example.test/one.png?v=1","mediaRef":"https://cdn.example.test/one.png?v=1","width":1200,"height":900,"altText":"Photo"},{"uploadId":"$secondId","previewRef":"https://cdn.example.test/two.png?v=1","mediaRef":"https://cdn.example.test/two.png?v=1","width":900,"height":1200,"altText":"Photo"}],"createdAt":"2026-09-12T12:00:00.000Z","isMine":true}',
            201,
          );
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FirebaseFixture(),
    );

    final confirmed = await repository.sendImages(
      recipientPublicProfileId: 'public-b',
      clientOperationId: 'gallery-operation-v4',
      imageUploadIds: const [firstId, secondId],
    );

    expect(confirmed.images.map((image) => image.uploadId), [
      firstId,
      secondId,
    ]);
    expect(confirmed.clientOperationId, 'gallery-operation-v4');
  });

  for (final status in [401, 403, 404, 500]) {
    test('$status refreshes Firebase only for one 401 retry', () async {
      final firebase = _FirebaseFixture();
      var calls = 0;
      final repository = HttpMessageRepository(
        AuthApiClient(
          client: MockClient((_) async {
            calls++;
            return http.Response(
              '{"error":{"code":"SAFE","message":"Request failed."}}',
              status,
            );
          }),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        firebase,
      );
      await expectLater(
        repository.history('public-b'),
        throwsA(isA<AuthApiException>()),
      );
      expect(calls, status == 401 ? 2 : 1);
      expect(firebase.refreshes, status == 401 ? [false, true] : [false]);
    });
  }

  test('list and history use bounded cursors without loading all data', () async {
    final paths = <Uri>[];
    final repository = HttpMessageRepository(
      AuthApiClient(
        client: MockClient((request) async {
          paths.add(request.url);
          if (request.url.path.endsWith('/conversations')) {
            return http.Response(
              '{"items":[{"conversationId":"conversation-b","peer":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null,"available":true},"latestMessage":{"id":"message-1","type":"TEXT","body":"Hello","createdAt":"2026-09-04T12:00:00.000Z","isMine":false},"updatedAt":"2026-09-04T12:00:00.000Z","unreadCount":1,"deliveryCandidateMessageId":"message-1"}],"nextCursor":null}',
              200,
            );
          }
          return http.Response(
            '{"peer":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null,"available":true},"canSend":true,"items":[],"receipt":{"deliveredThrough":null,"readThrough":null},"nextCursor":null}',
            200,
          );
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FirebaseFixture(),
    );
    final conversations = await repository.conversations(
      cursor: 'conversation-cursor',
    );
    final history = await repository.history(
      'public-b',
      cursor: 'message-cursor',
    );
    expect(conversations.items.single.deliveryCandidateMessageId, 'message-1');
    expect(history.receipt.deliveredThrough, isNull);
    expect(paths[0].queryParameters, {
      'limit': '20',
      'cursor': 'conversation-cursor',
    });
    expect(paths[1].queryParameters, {
      'limit': '40',
      'cursor': 'message-cursor',
    });
  });

  test('authenticated SSE parses only committed message events', () async {
    final firebase = _FirebaseFixture();
    final repository = HttpMessageRepository(
      AuthApiClient(
        client: MockClient((request) async {
          expect(request.url.path, '/api/v1/messages/events');
          expect(request.headers['accept'], 'text/event-stream');
          expect(
            request.headers['authorization'],
            'Bearer current-fixture-token',
          );
          return http.Response(
            'event: CONNECTED\ndata: {"type":"CONNECTED"}\n\n'
            'event: MESSAGE_CREATED\ndata: {"type":"MESSAGE_CREATED","conversationId":"conversation-b","peer":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null,"available":true},"message":{"id":"message-1","type":"TEXT","body":"Hello","createdAt":"2026-09-04T12:00:00.000Z","isMine":false},"conversationUnreadCount":1,"totalUnreadCount":3,"notification":{"id":"notification-1","type":"MESSAGE_RECEIVED","title":"New message","body":"sent you a message.","read":false,"createdAt":"2026-09-04T12:00:00.000Z","actor":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null},"action":{"kind":"PRIVATE_CONVERSATION","publicProfileId":"public-b"}}}\n\n',
            200,
            headers: {'content-type': 'text/event-stream; charset=utf-8'},
          );
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );
    final event = await (await repository.events()).first;
    expect(event.message!.id, 'message-1');
    expect(event.totalUnreadCount, 3);
    expect(firebase.refreshes, [false]);
  });

  test('SSE authentication forces one refresh only after a real 401', () async {
    final firebase = _FirebaseFixture();
    var calls = 0;
    final repository = HttpMessageRepository(
      AuthApiClient(
        client: MockClient((_) async {
          calls++;
          if (calls == 1) {
            return http.Response(
              '{"error":{"code":"UNAUTHENTICATED","message":"Rejected"}}',
              401,
            );
          }
          return http.Response(
            'data: {"type":"MESSAGE_CREATED","conversationId":"conversation-b","peer":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null,"available":true},"message":{"id":"message-1","type":"TEXT","body":"Hello","createdAt":"2026-09-04T12:00:00.000Z","isMine":false},"conversationUnreadCount":1,"totalUnreadCount":1,"notification":{"id":"notification-1","type":"MESSAGE_RECEIVED","title":"New message","body":"sent you a message.","read":false,"createdAt":"2026-09-04T12:00:00.000Z","actor":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null},"action":{"kind":"PRIVATE_CONVERSATION","publicProfileId":"public-b"}}}\n\n',
            200,
          );
        }),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      firebase,
    );
    expect((await (await repository.events()).first).message!.id, 'message-1');
    expect(firebase.refreshes, [false, true]);
    expect(calls, 2);
  });

  test(
    'SSE parses one normalized monotonic conversation receipt event',
    () async {
      final repository = HttpMessageRepository(
        AuthApiClient(
          client: MockClient(
            (_) async => http.Response(
              'data: {"type":"CONVERSATION_RECEIPT_UPDATED","conversationId":"conversation-b","peer":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null,"available":true},"receipt":{"deliveredThrough":{"messageId":"m2","messageCreatedAt":"2026-09-04T12:02:00.000Z","acknowledgedAt":"2026-09-04T12:03:00.000Z"},"readThrough":{"messageId":"m1","messageCreatedAt":"2026-09-04T12:01:00.000Z","acknowledgedAt":"2026-09-04T12:04:00.000Z"}}}\n\n',
              200,
            ),
          ),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FirebaseFixture(),
      );
      final event = await (await repository.events()).first;
      expect(event.type, MessageRealtimeEventType.receiptUpdated);
      expect(event.message, isNull);
      expect(event.receipt.deliveredThrough?.messageId, 'm2');
      expect(event.receipt.readThrough?.messageId, 'm1');
    },
  );

  test(
    'unread delivery and read acknowledgements use bounded authenticated endpoints',
    () async {
      final paths = <String>[];
      final repository = HttpMessageRepository(
        AuthApiClient(
          client: MockClient((request) async {
            paths.add(request.url.path);
            if (request.url.path.endsWith('unread-count')) {
              return http.Response('{"count":4}', 200);
            }
            expect(jsonDecode(request.body), {'throughMessageId': 'message-1'});
            return http.Response(
              '{"conversationId":"conversation-b","unreadCount":0,"totalUnreadCount":2,"receipt":{"deliveredThrough":{"messageId":"message-1","messageCreatedAt":"2026-09-04T12:00:00.000Z","acknowledgedAt":"2026-09-04T12:01:00.000Z"},"readThrough":null}}',
              200,
            );
          }),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FirebaseFixture(),
      );
      expect(await repository.unreadCount(), 4);
      final delivered = await repository.markDelivered(
        publicProfileId: 'public-b',
        throughMessageId: 'message-1',
      );
      expect(delivered.receipt.deliveredThrough?.messageId, 'message-1');
      final read = await repository.markRead(
        publicProfileId: 'public-b',
        throughMessageId: 'message-1',
      );
      expect(read.totalUnreadCount, 2);
      expect(paths, [
        '/api/v1/messages/unread-count',
        '/api/v1/messages/with/public-b/delivered',
        '/api/v1/messages/with/public-b/read',
      ]);
    },
  );

  test(
    'message actions use bounded authenticated endpoints and safe payloads',
    () async {
      final requests = <http.Request>[];
      const messageJson =
          '{"id":"message-1","type":"TEXT","body":"Updated","replyTo":null,"editedAt":"2026-09-13T12:00:30.000Z","deletedForEveryone":false,"forwarded":false,"reactions":[],"myReaction":null,"starred":true,"pinned":false,"createdAt":"2026-09-13T12:00:00.000Z","isMine":true}';
      final repository = HttpMessageRepository(
        AuthApiClient(
          client: MockClient((request) async {
            requests.add(request);
            if (request.url.path.endsWith('/info')) {
              return http.Response(
                '{"messageId":"message-1","sentAt":"2026-09-13T12:00:00.000Z","deliveredAt":null,"readAt":null}',
                200,
              );
            }
            if (request.url.path.endsWith('/forward-targets')) {
              return http.Response(
                '{"items":[{"publicProfileId":"public-c","displayName":"Chidi","avatarRef":null,"available":true}]}',
                200,
              );
            }
            if (request.url.path.endsWith('/delete')) {
              return http.Response(
                '{"messageId":"message-1","scope":"ME","message":$messageJson}',
                200,
              );
            }
            return http.Response(messageJson, 200);
          }),
          baseUri: Uri.parse('https://example.test/api/v1/'),
        ),
        _FirebaseFixture(),
      );

      expect(
        (await repository.edit(
          messageId: 'message-1',
          body: 'Updated',
        )).editedAt,
        isNotNull,
      );
      await repository.react(messageId: 'message-1', reaction: '❤️');
      await repository.setPreference(
        messageId: 'message-1',
        kind: 'STAR',
        enabled: true,
      );
      await repository.deleteMessage(messageId: 'message-1', scope: 'ME');
      expect((await repository.info('message-1')).deliveredAt, isNull);
      expect(
        (await repository.forwardTargets()).single.publicProfileId,
        'public-c',
      );
      await repository.forward(
        messageId: 'message-1',
        recipientPublicProfileId: 'public-c',
        clientOperationId: 'operation-forward',
      );

      expect(
        requests.map((value) => value.url.path),
        containsAll([
          '/api/v1/messages/message-1',
          '/api/v1/messages/message-1/reaction',
          '/api/v1/messages/message-1/preference',
          '/api/v1/messages/message-1/delete',
          '/api/v1/messages/message-1/info',
          '/api/v1/messages/forward-targets',
          '/api/v1/messages/message-1/forward',
        ]),
      );
      expect(jsonDecode(requests[1].body), {'reaction': '❤️'});
      expect(jsonDecode(requests[2].body), {'kind': 'STAR', 'enabled': true});
      expect(jsonDecode(requests.last.body), {
        'recipientPublicProfileId': 'public-c',
        'clientOperationId': 'operation-forward',
      });
      expect(
        requests.every((value) => !value.body.contains('senderProfileId')),
        true,
      );
    },
  );

  test('SSE parses bounded edit delete and reaction mutation events', () async {
    final repository = HttpMessageRepository(
      AuthApiClient(
        client: MockClient(
          (_) async => http.Response(
            'data: {"type":"MESSAGE_UPDATED","conversationId":"conversation-b","peer":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null,"available":true},"messageId":"message-1","message":{"id":"message-1","type":"TEXT","body":"Edited","editedAt":"2026-09-13T12:00:30.000Z","deletedForEveryone":false,"forwarded":false,"reactions":[],"createdAt":"2026-09-13T12:00:00.000Z","isMine":false}}\n\n'
            'data: {"type":"MESSAGE_REACTION_UPDATED","conversationId":"conversation-b","peer":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null,"available":true},"messageId":"message-1","reactions":[{"reaction":"👍","count":2,"reactedByViewer":false}]}\n\n'
            'data: {"type":"MESSAGE_DELETED","conversationId":"conversation-b","peer":{"publicProfileId":"public-b","displayName":"Bola","avatarRef":null,"available":true},"messageId":"message-1","message":{"id":"message-1","type":"TEXT","body":null,"editedAt":null,"deletedForEveryone":true,"forwarded":false,"reactions":[],"createdAt":"2026-09-13T12:00:00.000Z","isMine":false}}\n\n',
            200,
            headers: {'content-type': 'text/event-stream; charset=utf-8'},
          ),
        ),
        baseUri: Uri.parse('https://example.test/api/v1/'),
      ),
      _FirebaseFixture(),
    );
    final events = await (await repository.events()).take(3).toList();
    expect(events.map((event) => event.type), [
      MessageRealtimeEventType.messageUpdated,
      MessageRealtimeEventType.reactionUpdated,
      MessageRealtimeEventType.messageDeleted,
    ]);
    expect(events[0].message?.body, 'Edited');
    expect(events[1].reactions.single.count, 2);
    expect(events[2].message?.deletedForEveryone, true);
  });
}
