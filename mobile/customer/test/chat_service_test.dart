import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/chat_service.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'customer-test-token',
    });
  });

  tearDown(() {
    AuthService.replaceHttpClientForTesting(http.Client());
  });

  test(
    'loads shipment chat, messages, and read state in one documented call',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/shipments/12/chat');
          expect(request.url.queryParameters, isEmpty);
          return _response({
            'chat': {'id': 'chat-1', 'open': true, 'unreadMessages': 2},
            'messages': [
              {
                'id': '40',
                'type': 'image',
                'text': null,
                'photoUrl': 'https://example.test/photo',
                'location': null,
                'from': 'driver',
                'mine': false,
                'createdAt': '2026-12-19T10:00:00Z',
                'readAt': null,
              },
            ],
            'hasMore': true,
          });
        }),
      );

      final snapshot = await ChatService().getShipmentChat('12');

      expect(snapshot.meta.chatId, 'chat-1');
      expect(snapshot.meta.unreadCount, 2);
      expect(snapshot.meta.isClosed, isFalse);
      expect(snapshot.messages.single.imageUrl, 'https://example.test/photo');
      expect(snapshot.messages.single.isCustomer, isFalse);
      expect(snapshot.hasMore, isTrue);
    },
  );

  test(
    'refreshes unread chat metadata without marking messages read',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/shipments/12');
          return _response({
            'shipment': {
              'id': '12',
              'status': 'driver_assigned',
              'chat': {'id': 'chat-1', 'open': true, 'unreadMessages': 3},
            },
          });
        }),
      );

      final meta = await ChatService().getShipmentChatMeta('12');

      expect(meta.chatId, 'chat-1');
      expect(meta.unreadCount, 3);
      expect(meta.isClosed, isFalse);
    },
  );

  test(
    'loads Group chat history using documented before and after queries',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.url.path, '/api/shipment-groups/group-4/chat');
          expect(request.url.queryParameters, {'after': '40'});
          return _response({
            'chat': {'id': 'chat-4', 'open': false},
            'messages': [],
            'hasMore': false,
          });
        }),
      );

      final snapshot = await ChatService().getGroupChat('group-4', after: '40');

      expect(snapshot.meta.isClosed, isTrue);
      expect(snapshot.messages, isEmpty);
      expect(snapshot.hasMore, isFalse);
    },
  );

  test(
    'sends documented text and location payloads for both chat types',
    () async {
      final requests = <http.Request>[];
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          requests.add(request);
          return _response({
            'message': {
              'id': '${requests.length}',
              'type': 'text',
              'text': 'At the gate',
              'from': 'customer',
              'mine': true,
              'createdAt': '2026-12-19T10:00:00Z',
            },
          }, statusCode: 201);
        }),
      );

      final service = ChatService();
      await service.sendShipmentMessage(
        '12',
        type: 'text',
        content: 'At the gate',
      );
      await service.sendGroupMessage(
        'group-4',
        type: 'location',
        lat: 30.04,
        lng: 31.23,
      );

      expect(requests[0].url.path, '/api/shipments/12/chat');
      expect(jsonDecode(requests[0].body), {'text': 'At the gate'});
      expect(requests[1].url.path, '/api/shipment-groups/group-4/chat');
      expect(jsonDecode(requests[1].body), {
        'location': {'lat': 30.04, 'lng': 31.23},
      });
    },
  );

  test(
    'photo upload uses PUT and consumes the returned image message',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.method, 'PUT');
          expect(request.url.path, '/api/shipments/12/chat/photo');
          expect(request.headers['content-type'], 'image/png');
          expect(request.bodyBytes, [0x89, 0x50]);
          return _response({
            'message': {
              'id': 'photo-1',
              'type': 'image',
              'photoUrl': 'https://example.test/photo',
              'from': 'customer',
              'mine': true,
              'createdAt': '2026-12-19T10:00:00Z',
            },
          }, statusCode: 201);
        }),
      );

      final message = await ChatService().uploadShipmentPhoto('12', [
        0x89,
        0x50,
      ], 'image/png');

      expect(message.id, 'photo-1');
      expect(message.imageUrl, 'https://example.test/photo');
    },
  );
}

http.Response _response(Map<String, dynamic> body, {int statusCode = 200}) =>
    http.Response(
      jsonEncode(body),
      statusCode,
      headers: {'content-type': 'application/json'},
    );
