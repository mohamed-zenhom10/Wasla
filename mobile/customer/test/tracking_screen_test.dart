import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/pages/driver_matching_page.dart';
import 'package:main/pages/tracking_screen.dart';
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

  testWidgets('does not overlap periodic tracking requests', (tester) async {
    final pendingTrackingResponse = Completer<http.Response>();
    var trackingRequests = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/shipments/12/tracking') {
          trackingRequests++;
          return pendingTrackingResponse.future;
        }
        if (request.url.path == '/api/shipments/12') {
          return _response({
            'shipment': {'id': '12', 'status': 'searching_driver'},
          });
        }
        return _response({});
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: TrackingScreen(shipmentId: '12')),
    );
    await tester.pump();
    expect(trackingRequests, 1);

    await tester.pump(const Duration(seconds: 10));
    expect(trackingRequests, 1);

    pendingTrackingResponse.complete(
      _response({
        'tracking': {
          'shipmentStatus': 'searching_driver',
          'tripId': null,
          'tripStatus': null,
          'signal': null,
          'nextStop': null,
          'driverLocation': null,
        },
      }),
    );
    await tester.pump();
    await tester.pump();

    expect(trackingRequests, 1);
  });

  testWidgets('returns to driver search when a driver cancels before loading', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var trackingRequests = 0;
    var shipmentRequests = 0;

    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/shipments/12/tracking') {
          trackingRequests++;
          return _response({
            'tracking': trackingRequests == 1
                ? {
                    'shipmentStatus': 'driver_assigned',
                    'tripId': '7',
                    'tripStatus': 'heading_to_pickup',
                    'signal': 'live',
                    'nextStop': 'pickup',
                    'driverLocation': {'lat': 30.02, 'lng': 31.22},
                  }
                : {
                    'shipmentStatus': 'searching_driver',
                    'tripId': null,
                    'tripStatus': null,
                    'signal': null,
                    'nextStop': null,
                    'driverLocation': null,
                  },
          });
        }
        if (request.url.path == '/api/shipments/12') {
          shipmentRequests++;
          return _response({
            'shipment': {
              'id': '12',
              'status': shipmentRequests == 1
                  ? 'driver_assigned'
                  : 'searching_driver',
              'pickup': {'address': 'Pickup', 'lat': 30.0, 'lng': 31.0},
              'dropoff': {'address': 'Drop-off', 'lat': 30.1, 'lng': 31.1},
              if (shipmentRequests == 1)
                'trip': {'id': '7', 'status': 'heading_to_pickup'},
            },
          });
        }
        return _response({});
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: TrackingScreen(shipmentId: '12')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TrackingScreen), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(trackingRequests, greaterThanOrEqualTo(2));
    expect(find.byType(DriverMatchingPage), findsOneWidget);
  });
}

http.Response _response(Map<String, dynamic> body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);
