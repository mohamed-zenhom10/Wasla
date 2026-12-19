import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/notification_service.dart';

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
    'parses the documented unread count and readAt notification field',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path == '/api/me/notifications/unread-count') {
            return _response({'unreadCount': 3});
          }
          return _response({
            'notifications': [
              {
                'id': 'n1',
                'type': 'driver_assigned',
                'title': 'Driver assigned',
                'body': 'A driver accepted your request',
                'data': {'shipmentId': '12', 'groupId': null},
                'readAt': '2026-12-19T10:00:00Z',
                'createdAt': '2026-12-19T09:00:00Z',
              },
              {
                'id': 'n2',
                'type': 'delivered',
                'title': 'Delivered',
                'body': 'Your shipment was delivered',
                'data': {'shipmentId': '13'},
                'readAt': null,
                'createdAt': '2026-12-19T09:30:00Z',
              },
            ],
            'page': 1,
            'hasMore': false,
            'unreadCount': 1,
          });
        }),
      );

      final service = NotificationService();
      expect((await service.getUnreadCount()).count, 3);

      final page = await service.getNotifications();
      expect(page.unreadCount, 1);
      expect(page.notifications[0].read, isTrue);
      expect(page.notifications[1].read, isFalse);
    },
  );
}

http.Response _response(Map<String, dynamic> body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);
