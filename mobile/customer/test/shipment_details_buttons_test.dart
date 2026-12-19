import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:main/pages/shipment_details_page.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/theme/app_theme.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': 'test-token',
    });
    AuthService.replaceHttpClientForTesting(
      http_testing.MockClient((request) async {
        if (request.url.path == '/api/shipments/12') {
          return http.Response(
            jsonEncode({
              'shipment': {
                'id': '12',
                'status': 'draft',
                'cargoCategoryId': '1',
                'cargoDescription': 'Chair',
                'itemCount': 1,
                'helpersCount': 0,
                'pickup': {'address': 'Pickup', 'lat': 30.0, 'lng': 31.0},
                'dropoff': {'address': 'Dropoff', 'lat': 30.1, 'lng': 31.1},
              },
            }),
            200,
          );
        }
        if (request.url.path == '/api/catalog') {
          return http.Response(
            jsonEncode({
              'cargoCategories': [
                {'id': '1', 'nameEn': 'Furniture', 'sizes': []},
              ],
              'vehicleTypes': [],
              'settings': {'minScheduleLeadMinutes': 30},
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      }),
    );
  });

  testWidgets('draft shipment edit button opens cargo category page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: ShipmentDetailsPage(shipmentId: '12')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edit draft shipment'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('What are you moving?'), findsOneWidget);
  });

  testWidgets(
    'wallet request sends once and displays backend balance rejection',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var requestCount = 0;
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          if (request.url.path == '/api/shipments/12') {
            return http.Response(
              jsonEncode({
                'shipment': {
                  'id': '12',
                  'status': 'draft',
                  'paymentMethod': 'wallet',
                  'acceptedQuote': {
                    'id': '30',
                    'vehicleTypeId': '2',
                    'status': 'accepted',
                    'recommended': true,
                    'customerAmount': '630.18',
                    'helpersCount': 0,
                    'helpersAmount': '0.00',
                    'expiresAt': DateTime.now()
                        .add(const Duration(minutes: 10))
                        .toIso8601String(),
                  },
                },
              }),
              200,
            );
          }
          if (request.url.path == '/api/shipments/12/request') {
            requestCount++;
            expect(request.method, 'POST');
            expect(request.bodyBytes, isEmpty);
            await Future<void>.delayed(const Duration(milliseconds: 50));
            return http.Response(
              jsonEncode({
                'error': {
                  'code': 'WALLET_TOO_LOW',
                  'message': 'Wallet balance is too low.',
                },
              }),
              409,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(home: ShipmentDetailsPage(shipmentId: '12')),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      final confirmButton = find.text('Confirm shipment', skipOffstage: false);
      await tester.ensureVisible(confirmButton);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      expect(requestCount, 1);
      expect(find.textContaining('wallet balance is too low'), findsOneWidget);
    },
  );

  testWidgets(
    'rating validates selection, submits once, and refreshes eligibility',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var reviewed = false;
      var reviewRequests = 0;
      AuthService.replaceHttpClientForTesting(
        http_testing.MockClient((request) async {
          if (request.url.path == '/api/shipments/12') {
            return http.Response(
              jsonEncode({
                'shipment': {
                  'id': '12',
                  'status': 'delivered',
                  'canReview': !reviewed,
                  if (reviewed)
                    'myReview': {
                      'id': 'review-1',
                      'rating': 4,
                      'createdAt': '2026-12-19T10:00:00Z',
                    },
                },
              }),
              200,
            );
          }
          if (request.url.path == '/api/catalog') {
            return http.Response(
              jsonEncode({
                'cargoCategories': [],
                'vehicleTypes': [],
                'reviewTags': [],
                'settings': {'minScheduleLeadMinutes': 30},
              }),
              200,
            );
          }
          if (request.url.path == '/api/shipments/12/review') {
            reviewRequests++;
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {'rating': 4});
            reviewed = true;
            return http.Response(
              jsonEncode({
                'shipment': {
                  'id': '12',
                  'status': 'delivered',
                  'canReview': false,
                  'myReview': {
                    'id': 'review-1',
                    'rating': 4,
                    'createdAt': '2026-12-19T10:00:00Z',
                  },
                },
              }),
              201,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(home: ShipmentDetailsPage(shipmentId: '12')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('How was your move?'));
      await tester.tap(find.text('How was your move?'));
      await tester.pumpAndSettle();

      expect(find.text('Rate Your Move'), findsOneWidget);
      await tester.tap(find.text('Submit rating'));
      await tester.pump();
      expect(find.textContaining('Select a driver rating'), findsOneWidget);
      expect(reviewRequests, 0);

      await tester.tap(find.byIcon(Icons.star_border).at(3));
      await tester.tap(find.text('Submit rating'));
      await tester.pumpAndSettle();

      expect(reviewRequests, 1);
      expect(find.text('How was your move?'), findsNothing);
    },
  );

  testWidgets('cancelled shipments do not expose actionable quote actions', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AuthService.replaceHttpClientForTesting(
      http_testing.MockClient((request) async {
        return http.Response(
          jsonEncode({
            'shipment': {
              'id': '12',
              'status': 'cancelled',
              'cargoCategoryId': '1',
              'cargoDescription': 'Chair',
              'itemCount': 1,
              'helpersCount': 0,
              'pickup': {'address': 'Pickup', 'lat': 30.0, 'lng': 31.0},
              'dropoff': {'address': 'Dropoff', 'lat': 30.1, 'lng': 31.1},
              'acceptedQuote': {
                'id': '30',
                'vehicleTypeId': '2',
                'status': 'accepted',
                'recommended': true,
                'customerAmount': '630.18',
                'helpersCount': 1,
                'helpersAmount': '50.00',
                'expiresAt': DateTime.now()
                    .add(const Duration(minutes: 10))
                    .toIso8601String(),
              },
            },
          }),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      const MaterialApp(home: ShipmentDetailsPage(shipmentId: '12')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cancelled'), findsWidgets);
    expect(find.text('Withdraw accepted price'), findsNothing);
    expect(find.text('Confirm shipment'), findsNothing);
    expect(find.text('Edit draft shipment'), findsNothing);
    expect(find.text('Request new quotes'), findsNothing);
  });

  testWidgets('delivered shipment status is visible with the unified style', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AuthService.replaceHttpClientForTesting(
      http_testing.MockClient((request) async {
        if (request.url.path == '/api/shipments/12') {
          return http.Response(
            jsonEncode({
              'shipment': {
                'id': '12',
                'status': 'delivered',
                'cargoCategoryId': '1',
                'cargoDescription': 'Chair',
                'itemCount': 1,
                'helpersCount': 0,
                'pickup': {'address': 'Pickup', 'lat': 30.0, 'lng': 31.0},
                'dropoff': {'address': 'Dropoff', 'lat': 30.1, 'lng': 31.1},
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      }),
    );
    await tester.pumpWidget(
      const MaterialApp(home: ShipmentDetailsPage(shipmentId: '12')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delivered'), findsOneWidget);
    final statusText = tester.widget<Text>(find.text('Delivered'));
    expect(statusText.style, AppTypography.headingSm);
  });
}
