import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/pages/profile_page.dart';
import 'package:main/services/auth_service.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'customer-test-token',
    });
  });

  tearDown(() {
    AuthService.replaceHttpClientForTesting(http.Client());
  });

  testWidgets(
    'notification polling runs only while the profile tab is active',
    (tester) async {
      var unreadCountRequests = 0;
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/me/notifications/unread-count');
          unreadCountRequests++;
          return http.Response(
            jsonEncode({'unreadCount': 2}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ProfilePage(isActive: false))),
      );
      await tester.pumpAndSettle();
      expect(unreadCountRequests, 0);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ProfilePage(isActive: true))),
      );
      await tester.pumpAndSettle();
      expect(unreadCountRequests, 1);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ProfilePage(isActive: false))),
      );
      await tester.pump(const Duration(seconds: 31));
      expect(unreadCountRequests, 1);
    },
  );
}
