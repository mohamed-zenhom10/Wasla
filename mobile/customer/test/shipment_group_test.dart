import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/shipment_group_service.dart';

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
}

http.Response _response(Map<String, dynamic> body, {int statusCode = 200}) =>
    http.Response(
      jsonEncode(body),
      statusCode,
      headers: const {'content-type': 'application/json'},
    );
