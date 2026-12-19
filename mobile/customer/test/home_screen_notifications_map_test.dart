import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:main/pages/location_picker_page.dart';
import 'package:main/pages/notifications_page.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/services/auth_service.dart';

void main() {
  int unreadCountResponse = 5;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'test-token',
    });
    unreadCountResponse = 5;

    AuthService.replaceHttpClientForTesting(
      http_testing.MockClient((request) async {
        // AuthService endpoints
        if (request.url.path.endsWith('/me/notifications/unread-count')) {
          return http.Response(
            jsonEncode({'unreadCount': unreadCountResponse}),
            200,
          );
        }
        if (request.url.path.endsWith('/me/notifications')) {
          return http.Response(
            jsonEncode({
              'notifications': [
                {
                  'id': 'notif_1',
                  'title': 'Test Notification',
                  'body': 'This is a test notification',
                  'type': 'system',
                  'readAt': null,
                  'createdAt': DateTime.now().toIso8601String(),
                },
              ],
              'page': 1,
              'hasMore': false,
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/me/wallet')) {
          return http.Response(
            jsonEncode({
              'wallet': {
                'balance': '100.00',
                'available': '100.00',
                'pendingTopups': {'count': 0, 'amount': '0.00'},
                'pendingWithdrawal': null,
                'defaultPaymentMethod': 'wallet',
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/me/shipments')) {
          return http.Response(
            jsonEncode({'shipments': [], 'page': 1, 'hasMore': false}),
            200,
          );
        }
        if (request.url.path.endsWith('/catalog')) {
          return http.Response(jsonEncode({'categories': []}), 200);
        }
        // TomTom map tiles - return 204 No Content to avoid network calls
        if (request.url.host.contains('tomtom.com') ||
            request.url.path.contains('/map/1/tile/')) {
          return http.Response('', 204);
        }
        // Photon search API
        if (request.url.host.contains('photon.komoot.io')) {
          return http.Response(
            jsonEncode({
              'type': 'FeatureCollection',
              'features': [
                {
                  'type': 'Feature',
                  'geometry': {
                    'type': 'Point',
                    'coordinates': [31.2357, 30.0444],
                  },
                  'properties': {
                    'name': 'Cairo',
                    'city': 'Cairo',
                    'country': 'Egypt',
                    'countrycode': 'eg',
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        // Nominatim search API
        if (request.url.host.contains('nominatim.openstreetmap.org') &&
            request.url.path.contains('/search')) {
          return http.Response(
            jsonEncode([
              {
                'place_id': 1,
                'licence': 'Data © OpenStreetMap contributors',
                'osm_type': 'node',
                'osm_id': 123,
                'lat': '30.0444',
                'lon': '31.2357',
                'display_name': 'Cairo, Egypt',
                'class': 'place',
                'type': 'city',
                'importance': 0.5,
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        // Nominatim reverse geocoding
        if (request.url.host.contains('nominatim.openstreetmap.org') &&
            request.url.path.contains('/reverse')) {
          return http.Response(
            jsonEncode({
              'place_id': 1,
              'licence': 'Data © OpenStreetMap contributors',
              'osm_type': 'node',
              'osm_id': 123,
              'lat': '30.0444',
              'lon': '31.2357',
              'display_name': 'Cairo, Egypt',
              'address': {'city': 'Cairo', 'country': 'Egypt'},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        // Photon reverse geocoding
        if (request.url.host.contains('photon.komoot.io') &&
            request.url.path.contains('/reverse')) {
          return http.Response(
            jsonEncode({
              'type': 'FeatureCollection',
              'features': [
                {
                  'type': 'Feature',
                  'geometry': {
                    'type': 'Point',
                    'coordinates': [31.2357, 30.0444],
                  },
                  'properties': {
                    'name': 'Cairo',
                    'city': 'Cairo',
                    'country': 'Egypt',
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('Notification bell displays unread count badge when > 0', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    unreadCountResponse = 5;

    await tester.pumpWidget(
      const MaterialApp(home: HomeScreen(isPreview: true)),
    );
    // Wait for the async _loadUnreadCount to complete
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('Notification badge is hidden when unread count is 0', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    unreadCountResponse = 0;

    await tester.pumpWidget(
      const MaterialApp(home: HomeScreen(isPreview: true)),
    );
    // Wait for the async _loadUnreadCount to complete
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('0'), findsNothing);
    expect(find.byIcon(Icons.notifications_none), findsOneWidget);
  });

  testWidgets('Group Order creation is hidden while Single Shipment remains', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(home: HomeScreen(isPreview: true)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('Create Group Order'), findsNothing);
    expect(find.text('Move something'), findsOneWidget);
  });

  testWidgets(
    'Notification bell opens NotificationsPage and refreshes count on return',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      unreadCountResponse = 3;

      await tester.pumpWidget(
        const MaterialApp(home: HomeScreen(isPreview: true)),
      );
      // Wait for the async _loadUnreadCount to complete
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('3'), findsOneWidget);

      // Tap notification bell
      await tester.tap(find.byIcon(Icons.notifications_none));
      await tester.pumpAndSettle();

      // Verify on Notifications page
      expect(find.byType(NotificationsPage), findsOneWidget);
      expect(find.text('Notifications'), findsWidgets);

      // Change mock unread count response to 0 (simulate read)
      unreadCountResponse = 0;

      // Tap back button
      await tester.tap(find.byType(BackButton));
      // Wait for _loadUnreadCount to be called on return
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      // Verify back on home screen and badge is updated (now 0, so hidden)
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('3'), findsNothing);
      expect(find.text('0'), findsNothing);
    },
  );

  testWidgets('View Map button opens LocationPickerPage in viewOnly mode', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(home: HomeScreen(isPreview: true)),
    );
    await tester.pumpAndSettle();

    // Find and tap View map button
    final viewMapBtn = find.text('View map');
    expect(viewMapBtn, findsOneWidget);

    await tester.tap(viewMapBtn);
    // Use pump with duration instead of pumpAndSettle to avoid waiting for map tiles
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    // Verify LocationPickerPage is displayed
    expect(find.byType(LocationPickerPage), findsOneWidget);
    // Title is only shown in the bottom confirm card, which is hidden in viewOnly mode.

    // Verify search bar and top back arrow are visible and enabled
    expect(find.byTooltip('Back'), findsOneWidget);
    // Search bar is present (at least one TextField in LocationPickerPage)
    final backBtn = find.byTooltip('Back');
    final ancestorLPP = find.ancestor(
      of: backBtn,
      matching: find.byType(LocationPickerPage),
    );
    expect(ancestorLPP, findsOneWidget);
    // Verify search TextField exists and is enabled
    final searchFields = find.descendant(
      of: ancestorLPP,
      matching: find.byType(TextField),
    );
    expect(searchFields, findsOneWidget);
    final searchField = tester.widget<TextField>(searchFields);
    expect(searchField.enabled, isNot(false));

    // Verify "Confirm location" button is NOT present
    expect(find.text('Confirm location'), findsNothing);

    // Verify back arrow returns to Home screen without errors
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets(
    'LocationPickerPage viewOnly mode keeps search enabled and hides confirm button',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: LocationPickerPage(title: 'Map view', viewOnly: true),
        ),
      );
      // Use pump with duration instead of pumpAndSettle to avoid waiting for map tiles
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      // Search input is visible and enabled
      expect(find.byType(TextField), findsOneWidget);
      final searchField = tester.widget<TextField>(find.byType(TextField));
      expect(searchField.enabled, isNot(false));

      // Confirm button is NOT present
      expect(find.text('Confirm location'), findsNothing);

      // Back button works
      expect(find.byTooltip('Back'), findsOneWidget);
    },
  );
}
