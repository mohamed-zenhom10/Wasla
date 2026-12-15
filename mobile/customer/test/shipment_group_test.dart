import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:main/components/customer_tracking_map.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/pages/group_pickup_page.dart';
import 'package:main/pages/group_quotes_page.dart';
import 'package:main/pages/group_driver_matching_page.dart';
import 'package:main/components/vehicle_price_card.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/services/tomtom_routing_service.dart';

void main() {
  const token = 'customer-test-token';
  late ShipmentGroupService service;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'wasla_auth_token': token,
      'wasla_user_data': jsonEncode({'role': 'customer'}),
    });
    service = ShipmentGroupService();
  });

  tearDown(() {
    AuthService.replaceHttpClientForTesting(http.Client());
  });

  test('getMyGroups parses documented summary fields', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/shipment-groups');
        expect(request.url.queryParameters, {'page': '1'});
        expect(request.headers['authorization'], 'Bearer $token');
        return _response({
          'groups': [
            {
              'id': 'G1',
              'status': 'draft',
              'pickupAddress': 'Nasr City',
              'stopsCount': 3,
              'customerAmount': '450.00',
              'vehicleTypeId': 'van',
              'createdAt': '2024-01-15T10:00:00Z',
            },
          ],
          'page': 1,
          'hasMore': false,
        });
      }),
    );

    final page = await service.getMyGroups();

    expect(page.groups, hasLength(1));
    expect(page.groups.single.id, 'G1');
    expect(page.groups.single.customerAmount, '450.00');
    expect(page.groups.single.vehicleTypeId, 'van');
    expect(
      page.groups.single.createdAt,
      DateTime.parse('2024-01-15T10:00:00Z'),
    );
  });

  test(
    'getGroup parses wrapped response, stop recipient, and photo objects',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.url.path, '/api/shipment-groups/G1');
          expect(request.headers['authorization'], 'Bearer $token');
          return _response({
            'group': {
              'id': 'G1',
              'status': 'draft',
              'pickup': {
                'address': 'Nasr City',
                'lat': 30.0444,
                'lng': 31.2357,
              },
              'stops': [
                {
                  'id': 'S1',
                  'order': 1,
                  'dropoff': {'address': 'Maadi', 'lat': 29.96, 'lng': 31.26},
                  'recipient': {'name': 'Customer', 'phone': '+201060975860'},
                  'photos': [
                    {
                      'id': 'P1',
                      'url': 'https://example.test/stop.jpg',
                      'uploadedAt': '2024-01-15T10:00:00Z',
                    },
                  ],
                },
              ],
              'quotes': [
                {
                  'vehicleTypeId': 'van',
                  'transportAmount': '400.00',
                  'helpersAmount': '50.00',
                  'groupDiscountAmount': '0.00',
                  'amount': '450.00',
                  'customerAmount': '450.00',
                  'status': 'offered',
                  'recommended': true,
                },
              ],
              'createdAt': '2024-01-15T10:00:00Z',
            },
          });
        }),
      );

      final group = await service.getGroup('G1');

      expect(group.id, 'G1');
      expect(group.pickup?.address, 'Nasr City');
      expect(group.stops.single.order, 1);
      expect(group.stops.single.recipientPhone, '+201060975860');
      expect(group.stops.single.photos.single.id, 'P1');
      expect(group.quotes.single.vehicleTypeId, 'van');
      expect(group.isEditable, isTrue);
    },
  );

  test(
    'addStop sends recipient and dropoff at the documented levels',
    () async {
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/shipment-groups/G1/stops');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['recipientName'], 'Sara');
          expect(body['recipientPhone'], '+201060975860');
          expect(body['dropoff'], {
            'address': 'Maadi',
            'lat': 29.96,
            'lng': 31.26,
            'notes': 'Call on arrival',
          });
          expect(body.containsKey('order'), isFalse);
          expect(body.containsKey('id'), isFalse);
          return _response({
            'group': {
              'id': 'G1',
              'status': 'draft',
              'stops': [
                {
                  'id': 'S1',
                  'order': 1,
                  'dropoff': {
                    'address': 'Maadi',
                    'lat': 29.96,
                    'lng': 31.26,
                    'notes': 'Call on arrival',
                  },
                  'recipient': {'name': 'Sara', 'phone': '+201060975860'},
                },
              ],
              'createdAt': '2024-01-15T10:00:00Z',
            },
          });
        }),
      );

      final stop = await service.addStop(
        groupId: 'G1',
        stop: GroupStop(
          address: 'Maadi',
          latitude: 29.96,
          longitude: 31.26,
          notes: 'Call on arrival',
          order: 1,
          recipientName: 'Sara',
          recipientPhone: '+201060975860',
        ),
      );

      expect(stop.id, 'S1');
      expect(stop.recipientName, 'Sara');
    },
  );

  test('getQuotes validates current group before requesting quotes', () async {
    var requestCount = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        requestCount++;
        if (request.method == 'GET') {
          expect(request.url.path, '/api/shipment-groups/G1');
          return _response({
            'group': {
              'id': 'G1',
              'status': 'draft',
              'stops': [
                {
                  'id': 'S1',
                  'order': 1,
                  'dropoff': {},
                  'photos': [
                    {'id': 'P1', 'url': 'one'},
                  ],
                },
                {
                  'id': 'S2',
                  'order': 2,
                  'dropoff': {},
                  'photos': [
                    {'id': 'P2', 'url': 'two'},
                  ],
                },
              ],
              'createdAt': '2024-01-15T10:00:00Z',
            },
          });
        }

        expect(request.method, 'POST');
        expect(request.url.path, '/api/shipment-groups/G1/quotes');
        expect(jsonDecode(request.body), {'pickupType': 'now'});
        return _response({
          'group': {
            'id': 'G1',
            'status': 'draft',
            'quotes': [
              {
                'vehicleTypeId': 'van',
                'transportAmount': '400.00',
                'helpersAmount': '50.00',
                'groupDiscountAmount': '0.00',
                'amount': '450.00',
                'customerAmount': '450.00',
                'status': 'offered',
                'recommended': true,
              },
            ],
            'createdAt': '2024-01-15T10:00:00Z',
          },
        });
      }),
    );

    final group = await service.getQuotes(groupId: 'G1', pickupType: 'now');

    expect(requestCount, 2);
    expect(group.quotes.single.vehicleTypeId, 'van');
  });

  test('tracking reads group status and per-stop tracking data', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/shipment-groups/G1/tracking');
        return _response({
          'tracking': {
            'status': 'in_progress',
            'signal': 'live',
            'driverLocation': {'lat': 30.04, 'lng': 31.23, 'accuracyM': 10.5},
            'stops': [
              {
                'stopId': 'S1',
                'address': 'Maadi',
                'status': 'pending',
                'order': 1,
                'tripId': 'T1',
                'tripStatus': 'heading_to_pickup',
                'nextStop': 'Maadi',
                'distanceToNextStopM': 500,
              },
            ],
          },
        });
      }),
    );

    final tracking = await service.getTracking('G1');

    expect(tracking.status, 'in_progress');
    expect(tracking.driverLocation?.latitude, 30.04);
    expect(tracking.driverLocation?.accuracyM, 10.5);
    expect(tracking.stops.single.tripId, 'T1');
    expect(tracking.stops.single.nextStop, 'Maadi');
  });

  test('cancelGroup accepts fee only after explicit caller input', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/shipment-groups/G1/cancel');
        expect(jsonDecode(request.body), {'acceptFee': true});
        return _response({
          'group': {
            'id': 'G1',
            'status': 'cancelled',
            'createdAt': '2024-01-15T10:00:00Z',
          },
          'message': 'Group order cancelled',
          'feeCharged': '50.00',
        });
      }),
    );

    final group = await service.cancelGroup(groupId: 'G1', acceptFee: true);

    expect(group.status, 'cancelled');
  });

  test('group stop serialization omits local ids and includes international recipient', () {
    final json = GroupStop(
      id: 'local-id',
      address: 'Test Address',
      latitude: 30,
      longitude: 31,
      order: 1,
      recipientName: 'Sara',
      recipientPhone: '+201060975860',
    ).toJson();

    expect(json.containsKey('id'), isFalse);
    expect(json.containsKey('order'), isFalse);
    expect(json['recipientName'], 'Sara');
    expect(json['recipientPhone'], '+201060975860');
    expect(json['dropoff'], {
      'address': 'Test Address',
      'lat': 30.0,
      'lng': 31.0,
    });
  });

  test('group cancellation errors preserve backend fee details', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return _response({
          'error': {
            'code': 'CANCEL_FEE',
            'message': 'Confirmation required',
            'details': {'fee': '50.00', 'feePerStop': '25.00'},
          },
        }, statusCode: 409);
      }),
    );

    await expectLater(
      service.cancelGroup(groupId: 'G1'),
      throwsA(
        isA<ShipmentGroupException>()
            .having((error) => error.code, 'code', 'CANCEL_FEE')
            .having((error) => error.statusCode, 'statusCode', 409)
            .having((error) => error.details?['fee'], 'fee', '50.00'),
      ),
    );
  });

  test('createGroupOrder rejects helper counts outside 0 to 10', () async {
    await expectLater(
      service.createGroupOrder(
        pickup: GroupPickup(
          address: 'Nasr City',
          latitude: 30.0444,
          longitude: 31.2357,
        ),
        helpersCount: 11,
      ),
      throwsA(
        isA<ShipmentGroupException>()
            .having((error) => error.field, 'field', 'helpersCount')
            .having(
              (error) => error.message,
              'message',
              'Helpers must be between 0 and 10.',
            ),
      ),
    );
  });

  test('scheduled group pickup validates lead time and 30-day limit', () async {
    await expectLater(
      service.getQuotes(
        groupId: 'G1',
        pickupType: 'scheduled',
        pickupAt: DateTime.now()
            .add(const Duration(minutes: 10))
            .toIso8601String(),
      ),
      throwsA(
        isA<ShipmentGroupException>().having(
          (error) => error.field,
          'field',
          'pickupAt',
        ),
      ),
    );

    await expectLater(
      service.getQuotes(
        groupId: 'G1',
        pickupType: 'scheduled',
        pickupAt: DateTime.now()
            .add(const Duration(days: 31))
            .toIso8601String(),
      ),
      throwsA(
        isA<ShipmentGroupException>().having(
          (error) => error.field,
          'field',
          'pickupAt',
        ),
      ),
    );
  });

  testWidgets('group pickup shows Now by default and helper limit warning', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: GroupPickupPage(onComplete: (_) {})),
    );

    expect(find.text('Now'), findsOneWidget);
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('You can choose up to 10 helpers'), findsOneWidget);
    expect(find.text('Choose pickup date and time'), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(find.byIcon(Icons.remove), findsNothing);

    final helperField = find.byKey(const ValueKey('group-helpers-count'));
    expect(tester.widget<TextFormField>(helperField).controller!.text, '0');
    await tester.enterText(helperField, '11');
    expect(tester.widget<TextFormField>(helperField).controller!.text, '10');
  });

  testWidgets(
    'accepting a Group Order price reviews every stop before group driver request',
    (tester) async {
      final methodsAndPaths = <String>[];
      var groupFetchCount = 0;
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          methodsAndPaths.add('${request.method} ${request.url.path}');
          if (request.url.path == '/api/catalog') {
            return _response({
              'categories': [
                {
                  'id': 'C1',
                  'nameEn': 'Furniture',
                  'sizes': [
                    {'id': 'SZ1', 'nameEn': 'Medium'},
                  ],
                },
              ],
              'vehicleTypes': [
                {'id': 'V1', 'nameEn': 'Pickup', 'imageUrl': null},
                {'id': 'V2', 'nameEn': 'Van', 'imageUrl': null},
              ],
              'settings': {},
            });
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/shipment-groups/G1') {
            groupFetchCount++;
            if (groupFetchCount > 1) {
              return _response(_groupResponse(status: 'searching_driver'));
            }
            return _response(_groupResponse());
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/shipment-groups/G1/quotes') {
            expect(jsonDecode(request.body), {'pickupType': 'now'});
            return _response(
              _groupResponse(
                quotes: [
                  {
                    'vehicleTypeId': 'V1',
                    'transportAmount': '400.00',
                    'helpersAmount': '25.00',
                    'groupDiscountAmount': '10.00',
                    'amount': '415.00',
                    'customerAmount': '415.00',
                    'status': 'offered',
                    'recommended': true,
                  },
                  {
                    'vehicleTypeId': 'V2',
                    'transportAmount': '500.00',
                    'helpersAmount': '25.00',
                    'groupDiscountAmount': '10.00',
                    'amount': '515.00',
                    'customerAmount': '515.00',
                    'status': 'offered',
                    'recommended': false,
                  },
                ],
              ),
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/shipment-groups/G1/quotes/accept') {
            expect(jsonDecode(request.body), {'vehicleTypeId': 'V2'});
            return _response(
              _groupResponse(
                accepted: true,
                quote: {
                  'vehicleTypeId': 'V2',
                  'transportAmount': '500.00',
                  'helpersAmount': '25.00',
                  'groupDiscountAmount': '10.00',
                  'amount': '515.00',
                  'customerAmount': '515.00',
                  'status': 'accepted',
                  'recommended': true,
                  'stops': [
                    {'stopId': 'S1', 'customerAmount': '205.00'},
                    {'stopId': 'S2', 'customerAmount': '210.00'},
                  ],
                },
              ),
            );
          }
          if (request.method == 'POST' &&
              request.url.path == '/api/shipment-groups/G1/request') {
            return _response(_groupResponse(status: 'searching_driver'));
          }
          fail('Unexpected request: ${request.method} ${request.url}');
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(home: GroupQuotesPage(groupId: 'G1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Price'), findsOneWidget);
      expect(find.text('Pickup'), findsOneWidget);
      expect(find.text('415.00'), findsOneWidget);
      expect(find.text('Recommended'), findsOneWidget);
      var priceCards = tester
          .widgetList<VehiclePriceCard>(find.byType(VehiclePriceCard))
          .toList();
      expect(priceCards, hasLength(2));
      expect(priceCards[0].recommended, isTrue);
      expect(priceCards[0].selected, isTrue);
      expect(priceCards[1].selected, isFalse);
      await tester.tap(find.text('Van'));
      await tester.pump();
      priceCards = tester
          .widgetList<VehiclePriceCard>(find.byType(VehiclePriceCard))
          .toList();
      expect(priceCards[0].selected, isFalse);
      expect(priceCards[1].selected, isTrue);

      await tester.tap(find.text('Accept Price'));
      await tester.pumpAndSettle();
      expect(find.text('Review Group Order'), findsOneWidget);
      expect(find.text('First stop cargo'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Second stop cargo'), findsOneWidget);

      await tester.tap(find.text('Request Drivers'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(GroupDriverMatchingPage), findsOneWidget);
      expect(find.text('Group Order #G1'), findsOneWidget);
      expect(methodsAndPaths, contains('POST /api/shipment-groups/G1/request'));
      expect(
        methodsAndPaths
            .where(
              (request) => request == 'POST /api/shipment-groups/G1/quotes',
            )
            .length,
        1,
      );
      expect(
        methodsAndPaths.any((request) => request.contains('/api/shipments/')),
        isFalse,
      );
    },
  );

  testWidgets('group driver map shows the pickup and all Stops in order', (
    tester,
  ) async {
    final group = ShipmentGroup.fromJson(
      _groupResponse(status: 'searching_driver'),
    );
    final routing = _FakeTomTomRoutingService();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerTrackingMap.forGroup(
            group: group,
            height: 300,
            routing: routing,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final mapLayer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect(mapLayer.markers, hasLength(3));
    expect(mapLayer.markers[0].point, const LatLng(30, 31));
    expect(mapLayer.markers[1].point, const LatLng(30.1, 31.1));
    expect(mapLayer.markers[2].point, const LatLng(30.2, 31.2));
    expect(find.byTooltip('Pickup'), findsOneWidget);
    expect(find.byTooltip('Stop 1'), findsOneWidget);
    expect(find.byTooltip('Stop 2'), findsOneWidget);
    expect(routing.segments, hasLength(2));
    expect(find.byType(PolylineLayer), findsOneWidget);
    final polylineLayer = tester.widget<PolylineLayer>(
      find.byType(PolylineLayer),
    );
    expect(polylineLayer.polylines.single.points, hasLength(3));
  });

  testWidgets(
    'Edit explains search restrictions and Home leaves order active',
    (tester) async {
      final requests = <String>[];
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          requests.add('${request.method} ${request.url.path}');
          if (request.url.path == '/api/shipment-groups/G1') {
            return _response(_groupResponse(status: 'searching_driver'));
          }
          if (request.url.path == '/api/catalog') {
            return _response({
              'categories': [],
              'vehicleTypes': [],
              'settings': {},
            });
          }
          return _response({});
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(home: GroupDriverMatchingPage(groupId: 'G1')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.text('Edit'));
      await tester.tap(find.text('Edit'));
      await tester.pump();
      expect(
        find.textContaining(
          'not supported while this Group Order is searching for a driver',
        ),
        findsWidgets,
      );
      expect(requests.where((request) => request.startsWith('POST ')), isEmpty);

      await tester.ensureVisible(find.text('Go to Home'));
      await tester.tap(find.text('Go to Home'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(requests.where((request) => request.contains('/cancel')), isEmpty);
      expect(requests.where((request) => request.startsWith('POST ')), isEmpty);
    },
  );

  testWidgets('Cancel never accepts a fee without explicit confirmation', (
    tester,
  ) async {
    final cancelBodies = <String>[];
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path == '/api/shipment-groups/G1' &&
            request.method == 'GET') {
          return _response(_groupResponse(status: 'searching_driver'));
        }
        if (request.url.path == '/api/shipment-groups/G1/cancel' &&
            request.method == 'POST') {
          cancelBodies.add(request.body);
          final acceptsFee =
              request.body.isNotEmpty &&
              jsonDecode(request.body)['acceptFee'] == true;
          if (acceptsFee) {
            return _response(_groupResponse(status: 'cancelled'));
          }
          return _response({
            'error': {
              'code': 'CANCEL_FEE',
              'message': 'Confirmation required',
              'details': {'fee': '50.00', 'feePerStop': '25.00', 'stops': 2},
            },
          }, statusCode: 409);
        }
        if (request.url.path == '/api/catalog') {
          return _response({
            'categories': [],
            'vehicleTypes': [],
            'settings': {},
          });
        }
        return _response({});
      }),
    );

    await tester.pumpWidget(
      const MaterialApp(home: GroupDriverMatchingPage(groupId: 'G1')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Accept fee and cancel'), findsOneWidget);
    expect(cancelBodies, hasLength(1));
    expect(cancelBodies.single, isEmpty);

    await tester.tap(find.text('Keep order'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Finding your driver'), findsOneWidget);
    expect(cancelBodies, hasLength(1));

    await tester.ensureVisible(find.text('Cancel'));
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Accept fee and cancel'), findsOneWidget);
    expect(cancelBodies, hasLength(2));
    expect(cancelBodies.last, isEmpty);

    await tester.tap(find.text('Accept fee and cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(cancelBodies, hasLength(3));
    expect(jsonDecode(cancelBodies.last), {'acceptFee': true});
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets(
    'CARGO_LOADED keeps the Group Order and explains the restriction',
    (tester) async {
      final cancelRequests = <String>[];
      AuthService.replaceHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path == '/api/shipment-groups/G1' &&
              request.method == 'GET') {
            return _response(_groupResponse(status: 'searching_driver'));
          }
          if (request.url.path == '/api/shipment-groups/G1/cancel' &&
              request.method == 'POST') {
            cancelRequests.add(request.body);
            return _response({
              'error': {
                'code': 'CARGO_LOADED',
                'message': 'Cargo has already been loaded.',
              },
            }, statusCode: 409);
          }
          return _response({
            'categories': [],
            'vehicleTypes': [],
            'settings': {},
          });
        }),
      );

      await tester.pumpWidget(
        const MaterialApp(home: GroupDriverMatchingPage(groupId: 'G1')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(cancelRequests, hasLength(1));
      expect(find.textContaining('cargo has been loaded'), findsWidgets);
      expect(find.byType(GroupDriverMatchingPage), findsOneWidget);
    },
  );
}

Map<String, dynamic> _groupResponse({
  String status = 'draft',
  Map<String, dynamic>? quote,
  List<Map<String, dynamic>>? quotes,
  bool accepted = false,
}) {
  final price =
      quote ??
      {
        'vehicleTypeId': 'V1',
        'transportAmount': '400.00',
        'helpersAmount': '25.00',
        'groupDiscountAmount': '10.00',
        'amount': '415.00',
        'customerAmount': '415.00',
        'status': 'offered',
        'recommended': true,
      };
  return {
    'group': {
      'id': 'G1',
      'status': status,
      'pickup': {'address': 'Pickup address', 'lat': 30.0, 'lng': 31.0},
      'helpersCount': 0,
      'pickupType': 'now',
      'stops': [
        {
          'id': 'S1',
          'order': 1,
          'dropoff': {'address': 'First stop', 'lat': 30.1, 'lng': 31.1},
          'cargoCategoryId': 'C1',
          'sizeOptionId': 'SZ1',
          'cargoDescription': 'First stop cargo',
          'itemCount': 2,
          'weightKg': 12.5,
          'isFragile': true,
          'recipient': {'name': 'First Recipient', 'phone': '+201000000001'},
          'photos': [
            {'id': 'P1', 'url': 'https://example.test/one.jpg'},
          ],
        },
        {
          'id': 'S2',
          'order': 2,
          'dropoff': {'address': 'Second stop', 'lat': 30.2, 'lng': 31.2},
          'cargoCategoryId': 'C1',
          'sizeOptionId': 'SZ1',
          'cargoDescription': 'Second stop cargo',
          'itemCount': 1,
          'weightKg': 8,
          'isFragile': false,
          'recipient': {'name': 'Second Recipient', 'phone': '+201000000002'},
          'photos': [
            {'id': 'P2', 'url': 'https://example.test/two.jpg'},
          ],
        },
      ],
      'quotes': quotes ?? [price],
      'acceptedPrice': accepted ? price : null,
      'createdAt': '2024-01-15T10:00:00Z',
    },
  };
}

http.Response _response(Map<String, dynamic> body, {int statusCode = 200}) =>
    http.Response(
      jsonEncode(body),
      statusCode,
      headers: const {'content-type': 'application/json'},
    );

class _FakeTomTomRoutingService extends TomTomRoutingService {
  final segments = <(LatLng, LatLng)>[];

  @override
  Future<TomTomRoute> calculateRoute({
    required LatLng start,
    required LatLng destination,
  }) async {
    segments.add((start, destination));
    return TomTomRoute(
      points: [start, destination],
      distanceMeters: 1000,
      travelTimeSeconds: 120,
      trafficDelaySeconds: 0,
    );
  }
}
