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

  test('getMyGroups fetches paginated group orders', () async {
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
              'totalAmount': '450.00',
              'createdAt': '2024-01-15T10:00:00Z',
            },
            {
              'id': 'G2',
              'status': 'in_progress',
              'pickupAddress': 'Maadi',
              'stopsCount': 2,
              'totalAmount': '320.00',
              'createdAt': '2024-01-14T08:30:00Z',
            },
          ],
          'page': 1,
          'hasMore': true,
        });
      }),
    );

    final page = await service.getMyGroups(page: 1);

    expect(page.groups.length, 2);
    expect(page.page, 1);
    expect(page.hasMore, true);
    expect(page.groups.first.id, 'G1');
    expect(page.groups.first.status, 'draft');
    expect(page.groups.first.pickupAddress, 'Nasr City');
    expect(page.groups.first.stopsCount, 3);
    expect(page.groups.first.totalAmount, '450.00');
  });

  test('getGroup retrieves full group details', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/shipment-groups/G1');
        expect(request.headers['authorization'], 'Bearer $token');
        return _response({
          'shipmentGroup': {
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
                'address': 'Stop 1',
                'lat': 30.05,
                'lng': 31.24,
                'sequence': 1,
              },
              {
                'id': 'S2',
                'address': 'Stop 2',
                'lat': 30.06,
                'lng': 31.25,
                'sequence': 2,
              },
            ],
            'quotes': [
              {
                'id': 'Q1',
                'vehicleTypeId': '2',
                'transportAmount': '400.00',
                'helpersAmount': '50.00',
                'groupDiscountAmount': '0.00',
                'amount': '450.00',
                'customerAmount': '450.00',
                'status': 'offered',
                'recommended': true,
                'expiresAt': '2024-01-15T12:00:00Z',
              },
            ],
            'createdAt': '2024-01-15T10:00:00Z',
          },
        });
      }),
    );

    final group = await service.getGroup('G1');

    expect(group.id, 'G1');
    expect(group.status, 'draft');
    expect(group.pickup?.address, 'Nasr City');
    expect(group.stops.length, 2);
    expect(group.stops.first.sequence, 1);
    expect(group.quotes.single.id, 'Q1');
    expect(group.quotes.single.recommended, true);
    expect(group.isEditable, true);
  });

  test('getQuotes parses quotes with expired status', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/shipment-groups/G1/quotes');
        expect(request.headers['authorization'], 'Bearer $token');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['pickupType'], 'now');
        return _response({
          'group': {
            'quotes': [
              {
                'id': 'Q1',
                'vehicleTypeId': '2',
                'transportAmount': '400.00',
                'helpersAmount': '50.00',
                'groupDiscountAmount': '0.00',
                'amount': '450.00',
                'customerAmount': '450.00',
                'status': 'offered',
                'recommended': true,
                'expiresAt': DateTime.now().add(const Duration(hours: 1)).toIso8601String(),
              },
              {
                'id': 'Q2',
                'vehicleTypeId': '3',
                'transportAmount': '500.00',
                'helpersAmount': '0.00',
                'groupDiscountAmount': '0.00',
                'amount': '500.00',
                'customerAmount': '500.00',
                'status': 'offered',
                'recommended': false,
                'expiresAt': '2020-01-01T00:00:00Z',
              },
            ],
          },
        });
      }),
    );

    final quotes = await service.getQuotes(groupId: 'G1', pickupType: 'now');

    expect(quotes.length, 2);
    expect(quotes.first.isExpired, false);
    expect(quotes.last.isExpired, true);
  });

  test('acceptQuote calls accept endpoint and returns updated group', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/shipment-groups/G1/quotes/accept');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['vehicleTypeId'], '2');
        expect(request.headers['authorization'], 'Bearer $token');
        return _response({
          'shipmentGroup': {
            'id': 'G1',
            'status': 'driver_assigned',
            'acceptedPrice': {
              'id': 'Q1',
              'vehicleTypeId': '2',
              'transportAmount': '400.00',
              'helpersAmount': '50.00',
              'groupDiscountAmount': '0.00',
              'amount': '450.00',
              'customerAmount': '450.00',
              'status': 'accepted',
              'recommended': true,
              'expiresAt': '2024-01-15T12:00:00Z',
              'acceptedAt': '2024-01-15T10:30:00Z',
            },
            'createdAt': '2024-01-15T10:00:00Z',
          },
        });
      }),
    );

    final group = await service.acceptQuote(groupId: 'G1', vehicleTypeId: '2');

    expect(group.acceptedPrice?.id, 'Q1');
    expect(group.acceptedPrice?.status, 'accepted');
    expect(group.acceptedPrice?.acceptedAt, isNotNull);
    expect(group.isEditable, false);
  });

  test('getTracking parses tracking data', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.url.path, '/api/shipment-groups/G1/tracking');
        expect(request.headers['authorization'], 'Bearer $token');
        return _response({
          'tracking': {
            'groupStatus': 'in_progress',
            'tripId': 'T1',
            'tripStatus': 'heading_to_pickup',
            'signal': 'live',
            'nextStop': 'Stop 1',
            'driverLocation': {'lat': 30.04, 'lng': 31.23, 'address': 'Pickup'},
            'driverAccuracyM': 10.5,
            'distanceToNextStopM': 500,
            'stops': [
              {
                'id': 'S1',
                'address': 'Stop 1',
                'status': 'pending',
                'order': 1,
              },
              {
                'id': 'S2',
                'address': 'Stop 2',
                'status': 'pending',
                'order': 2,
              },
            ],
          },
        });
      }),
    );

    final tracking = await service.getTracking('G1');

    expect(tracking.groupStatus, 'in_progress');
    expect(tracking.tripId, 'T1');
    expect(tracking.tripStatus, 'heading_to_pickup');
    expect(tracking.signal, 'live');
    expect(tracking.nextStop, 'Stop 1');
    expect(tracking.driverLocation?.latitude, 30.04);
    expect(tracking.driverLocation?.longitude, 31.23);
    expect(tracking.driverAccuracyM, 10.5);
    expect(tracking.distanceToNextStopM, 500);
    expect(tracking.stops.length, 2);
  });

  test('requestDriver calls request endpoint and returns updated group', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/shipment-groups/G1/request');
        expect(request.headers['authorization'], 'Bearer $token');
        return _response({
          'group': {
            'id': 'G1',
            'status': 'searching_driver',
            'createdAt': '2024-01-15T10:00:00Z',
          },
        });
      }),
    );

    final group = await service.requestDriver('G1');

    expect(group.id, 'G1');
    expect(group.status, 'searching_driver');
  });

  test('withdrawPrice calls withdraw-price endpoint and returns updated group', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/shipment-groups/G1/withdraw-price');
        expect(request.headers['authorization'], 'Bearer $token');
        return _response({
          'group': {
            'id': 'G1',
            'status': 'draft',
            'acceptedPrice': null,
            'createdAt': '2024-01-15T10:00:00Z',
          },
        });
      }),
    );

    final group = await service.withdrawPrice('G1');

    expect(group.id, 'G1');
    expect(group.status, 'draft');
    expect(group.acceptedPrice, isNull);
  });

  test('updateGroup sends patch and returns updated group', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/shipment-groups/G1');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['helpersCount'], 3);
        expect(request.headers['authorization'], 'Bearer $token');
        return _response({
          'group': {
            'id': 'G1',
            'status': 'draft',
            'createdAt': '2024-01-15T10:00:00Z',
          },
        });
      }),
    );

    final group = await service.updateGroup(groupId: 'G1', body: {'helpersCount': 3});

    expect(group.id, 'G1');
    expect(group.status, 'draft');
  });

  test('cancelGroup sends reason and returns result', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/shipment-groups/G1/cancel');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['reason'], 'Changed my mind');
        expect(body['acceptFee'], true);
        expect(request.headers['authorization'], 'Bearer $token');
        return _response({
          'success': true,
          'message': 'Group order cancelled',
          'group': {
            'id': 'G1',
            'status': 'cancelled',
          },
          'feeCharged': '50.00',
        });
      }),
    );

    final result = await service.cancelGroup(groupId: 'G1', reason: 'Changed my mind', acceptFee: true);

    expect(result.success, true);
    expect(result.message, 'Group order cancelled');
    expect(result.group?.status, 'cancelled');
    expect(result.feeCharged, '50.00');
  });

  test('createGroupOrder handles wrapped response', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/shipment-groups');
        return _response({
          'group': {
            'id': 'GNEW',
            'status': 'draft',
            'createdAt': '2024-01-15T10:00:00Z',
          },
        }, statusCode: 201);
      }),
    );

    final group = await service.createGroupOrder(
      pickup: GroupPickup(
        address: 'Nasr City',
        latitude: 30.0444,
        longitude: 31.2357,
      ),
      helpersCount: 1,
    );

    expect(group.id, 'GNEW');
    expect(group.status, 'draft');
  });

  test('createGroupOrder handles raw response', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return _response({
          'id': 'GNEW_RAW',
          'status': 'draft',
          'createdAt': '2024-01-15T10:00:00Z',
        }, statusCode: 201);
      }),
    );

    final group = await service.createGroupOrder(
      pickup: GroupPickup(
        address: 'Nasr City',
        latitude: 30.0444,
        longitude: 31.2357,
      ),
      helpersCount: 1,
    );

    expect(group.id, 'GNEW_RAW');
    expect(group.status, 'draft');
  });

  test('maps field validation and ROLE_REQUIRED errors', () async {
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return _response({
          'error': {
            'code': 'INVALID_INPUT',
            'message': 'Pickup address is required',
            'field': 'pickup.address',
          },
        }, statusCode: 400);
      }),
    );

    await expectLater(
      service.getGroup('G1'),
      throwsA(
        isA<ShipmentGroupException>()
            .having((error) => error.statusCode, 'statusCode', 400)
            .having((error) => error.message, 'message', contains('Pickup address')),
      ),
    );

    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        return _response({
          'error': {'code': 'ROLE_REQUIRED', 'message': 'Role required'},
        }, statusCode: 403);
      }),
    );

    await expectLater(
      service.getGroup('G1'),
      throwsA(
        isA<ShipmentGroupException>().having(
          (error) => error.statusCode,
          'statusCode',
          403,
        ),
      ),
    );
  });

  test('requires a customer token', () async {
    FlutterSecureStorage.setMockInitialValues({});
    var requests = 0;
    AuthService.replaceHttpClientForTesting(
      MockClient((request) async {
        requests++;
        return _response({});
      }),
    );

    await expectLater(
      service.getGroup('G1'),
      throwsA(
        isA<ShipmentGroupException>().having(
          (error) => error.message,
          'message',
          contains('Please sign in with a Customer account to continue'),
        ),
      ),
    );
    expect(requests, 0);
  });

  test('ShipmentGroupListItem parses createdAt for sorting', () {
    final item = ShipmentGroupListItem.fromJson({
      'id': 'G1',
      'status': 'draft',
      'pickupAddress': 'Test',
      'stopsCount': 2,
      'totalAmount': '100.00',
      'createdAt': '2024-01-15T10:00:00Z',
      'nextStop': 'Stop 1',
      'driverName': 'Ahmed',
      'driverPhone': '+20100000000',
    });

    expect(item.id, 'G1');
    expect(item.createdAt, DateTime.parse('2024-01-15T10:00:00Z'));
    expect(item.nextStop, 'Stop 1');
    expect(item.driverName, 'Ahmed');
  });

  test('ShipmentGroupListItem handles missing createdAt', () {
    final item = ShipmentGroupListItem.fromJson({
      'id': 'G1',
      'status': 'draft',
    });

    expect(item.createdAt, isNull);
  });

  test('GroupStop copyWith updates only specified fields', () {
    final original = GroupStop(
      id: 'S1',
      address: 'Original',
      latitude: 30.0,
      longitude: 31.0,
      sequence: 1,
    );

    final updated = original.copyWith(address: 'Updated', sequence: 2);

    expect(updated.id, 'S1');
    expect(updated.address, 'Updated');
    expect(updated.latitude, 30.0);
    expect(updated.longitude, 31.0);
    expect(updated.sequence, 2);
  });

  test('GroupQuote.isExpired works correctly', () {
    final activeQuote = GroupQuote(
      id: 'Q1',
      vehicleTypeId: '2',
      transportAmount: '100.00',
      helpersAmount: '0.00',
      groupDiscountAmount: '0.00',
      amount: '100.00',
      customerAmount: '100.00',
      status: 'offered',
      recommended: true,
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
    );

    final expiredQuote = GroupQuote(
      id: 'Q2',
      vehicleTypeId: '2',
      transportAmount: '100.00',
      helpersAmount: '0.00',
      groupDiscountAmount: '0.00',
      amount: '100.00',
      customerAmount: '100.00',
      status: 'offered',
      recommended: true,
      expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
    );

    final noExpiryQuote = GroupQuote(
      id: 'Q3',
      vehicleTypeId: '2',
      transportAmount: '100.00',
      helpersAmount: '0.00',
      groupDiscountAmount: '0.00',
      amount: '100.00',
      customerAmount: '100.00',
      status: 'offered',
      recommended: true,
      expiresAt: null,
    );

    expect(activeQuote.isExpired, false);
    expect(expiredQuote.isExpired, true);
    expect(noExpiryQuote.isExpired, false);
  });

  test('ShipmentGroup.isEditable and isCancellable logic', () {
    final draftGroup = ShipmentGroup(
      id: 'G1',
      status: 'draft',
      stops: [],
      quotes: [],
      createdAt: DateTime.now(),
      timeline: [],
    );

    final searchingGroup = ShipmentGroup(
      id: 'G2',
      status: 'searching_driver',
      stops: [],
      quotes: [],
      createdAt: DateTime.now(),
      timeline: [],
    );

    final acceptedGroup = ShipmentGroup(
      id: 'G3',
      status: 'driver_assigned',
      stops: [],
      quotes: [],
      acceptedPrice: GroupQuote(
        id: 'Q1',
        vehicleTypeId: '2',
        transportAmount: '100.00',
        helpersAmount: '0.00',
        groupDiscountAmount: '0.00',
        amount: '100.00',
        customerAmount: '100.00',
        status: 'accepted',
        recommended: true,
        expiresAt: null,
      ),
      createdAt: DateTime.now(),
      timeline: [],
    );

    expect(draftGroup.isEditable, true);
    expect(draftGroup.isCancellable, true);
    expect(draftGroup.canTrack, false);

    expect(searchingGroup.isEditable, false);
    expect(searchingGroup.isCancellable, true);
    expect(searchingGroup.canTrack, false);

    expect(acceptedGroup.isEditable, false);
    expect(acceptedGroup.isCancellable, true);
    expect(acceptedGroup.canTrack, true);
  });

  test('CancellationPreview.fromJson parses correctly', () {
    final preview = CancellationPreview.fromJson({
      'willBeCancelled': true,
      'cancellationFee': '50.00',
      'cancellationReason': 'Driver not assigned',
      'penaltyAmount': '25.00',
    });

    expect(preview.willBeCancelled, true);
    expect(preview.cancellationFee, '50.00');
    expect(preview.cancellationReason, 'Driver not assigned');
    expect(preview.penaltyAmount, '25.00');
  });

  test('GroupStop.toJson does not contain sequence field', () {
    final stop = GroupStop(
      id: 'S1',
      address: 'Test Address',
      latitude: 30.0,
      longitude: 31.0,
      sequence: 1,
    );

    final json = stop.toJson();

    expect(json.containsKey('sequence'), isFalse);
    expect(json['dropoff']['address'], 'Test Address');
  });

  test('GroupStop.toJson places cargoCategoryId at root level', () {
    final stop = GroupStop(
      id: 'S1',
      address: 'Test Address',
      latitude: 30.0,
      longitude: 31.0,
      sequence: 1,
      cargoCategoryId: 'CAT123',
      paymentMethod: 'cash',
      farePaidBy: 'sender',
      recipient: GroupRecipient(name: 'John', phone: '+20100000000'),
    );

    final json = stop.toJson();

    // Verify root-level fields (backend expects these at root per shipmentFields)
    expect(json.containsKey('sequence'), isFalse);
    expect(json['cargoCategoryId'], 'CAT123');
    expect(json['paymentMethod'], 'cash');
    expect(json['farePaidBy'], 'sender');
    // recipient is not a known field in backend (INVALID_INPUT error), so it should NOT be in JSON
    expect(json.containsKey('recipient'), isFalse);
    // Verify dropoff only contains location fields
    expect(json['dropoff']['address'], 'Test Address');
    expect(json['dropoff']['lat'], 30.0);
    expect(json['dropoff']['lng'], 31.0);
    expect(json['dropoff'].containsKey('cargoCategoryId'), isFalse);
    expect(json['dropoff'].containsKey('paymentMethod'), isFalse);
    expect(json['dropoff'].containsKey('farePaidBy'), isFalse);
    expect(json['dropoff'].containsKey('recipient'), isFalse);
  });

  test('GroupStop.toJson places cargoDescription at root level', () {
    final stop = GroupStop(
      id: 'S1',
      address: 'Test Address',
      latitude: 30.0,
      longitude: 31.0,
      sequence: 1,
      cargoCategoryId: 'CAT123',
      cargoDescription: 'Fragile electronics - handle with care',
      paymentMethod: 'cash',
      farePaidBy: 'sender',
      recipient: GroupRecipient(name: 'John', phone: '+20100000000'),
    );

    final json = stop.toJson();

    // Verify root-level fields including cargoDescription
    expect(json.containsKey('sequence'), isFalse);
    expect(json['cargoCategoryId'], 'CAT123');
    expect(json['cargoDescription'], 'Fragile electronics - handle with care');
    expect(json['paymentMethod'], 'cash');
    expect(json['farePaidBy'], 'sender');
    // recipient is not a known field in backend (INVALID_INPUT error), so it should NOT be in JSON
    expect(json.containsKey('recipient'), isFalse);
    // Verify dropoff only contains location fields and notes
    expect(json['dropoff']['address'], 'Test Address');
    expect(json['dropoff']['lat'], 30.0);
    expect(json['dropoff']['lng'], 31.0);
    expect(json['dropoff'].containsKey('cargoCategoryId'), isFalse);
    expect(json['dropoff'].containsKey('cargoDescription'), isFalse);
    expect(json['dropoff'].containsKey('paymentMethod'), isFalse);
    expect(json['dropoff'].containsKey('farePaidBy'), isFalse);
    expect(json['dropoff'].containsKey('recipient'), isFalse);
  });

  test('GroupStop.fromJson reads cargoDescription from root with dropoff fallback', () {
    // Test root level cargoDescription
    final jsonRoot = {
      'id': 'S1',
      'dropoff': {
        'address': 'Test Address',
        'lat': 30.0,
        'lng': 31.0,
      },
      'cargoDescription': 'Root level description',
      'sequence': 1,
    };
    final stopRoot = GroupStop.fromJson(jsonRoot);
    expect(stopRoot.cargoDescription, 'Root level description');

    // Test dropoff fallback for cargoDescription
    final jsonDropoff = {
      'id': 'S2',
      'dropoff': {
        'address': 'Test Address 2',
        'lat': 30.1,
        'lng': 31.1,
        'cargoDescription': 'Dropoff level description',
      },
      'sequence': 2,
    };
    final stopDropoff = GroupStop.fromJson(jsonDropoff);
    expect(stopDropoff.cargoDescription, 'Dropoff level description');
  });

  test('GroupStop.copyWith updates cargoDescription', () {
    final original = GroupStop(
      id: 'S1',
      address: 'Original',
      latitude: 30.0,
      longitude: 31.0,
      sequence: 1,
      cargoDescription: 'Original description',
    );

    final updated = original.copyWith(cargoDescription: 'Updated description');

    expect(updated.cargoDescription, 'Updated description');
    expect(updated.address, 'Original');
  });
}

http.Response _response(Map<String, dynamic> body, {int statusCode = 200}) =>
    http.Response(
      jsonEncode(body),
      statusCode,
      headers: const {'content-type': 'application/json'},
    );