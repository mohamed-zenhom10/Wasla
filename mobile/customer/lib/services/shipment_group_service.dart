import '../models/shipment_group.dart';
import '../models/shipment.dart';
import 'auth_service.dart';
import 'shipment_service.dart';

/// Service for managing group shipment orders.
/// All endpoints match the backend API contract exactly.
class ShipmentGroupService {
  static const String _basePath = '/shipment-groups';

  /// Gets the current user's group orders.
  /// GET /shipment-groups?page=:page&status=:status
  /// Response: { groups: [...], page, hasMore }
  Future<ShipmentGroupListPage> getMyGroups({int page = 1, String? status}) async {
    final query = <String, String>{'page': page.toString()};
    if (status != null) {
      query['status'] = status;
    }
    final response = await _request(
      'GET',
      _basePath,
      query: query,
    );
    return ShipmentGroupListPage.fromJson(response);
  }

  /// Creates a new group order with pickup location and helpers count.
  /// POST /shipment-groups
  /// Body: { pickup: {address, lat, lng, notes?, zoneId?}, helpersCount }
  Future<ShipmentGroup> createGroupOrder({
    required GroupPickup pickup,
    required int helpersCount,
  }) async {
    final body = {
      'pickup': pickup.toJson(),
      'helpersCount': helpersCount,
    };
    final response = await _request('POST', _basePath, body: body);
    return ShipmentGroup.fromJson(response);
  }

  /// Adds a drop-off stop to an existing group order.
  /// POST /shipment-groups/:id/stops
  /// Body: { address, lat, lng, notes?, sequence, paymentMethod?, farePaidBy?, recipient?: {name, phone}, deliveryCode? }
  Future<GroupStop> addStop({
    required String groupId,
    required GroupStop stop,
  }) async {
    final body = stop.toJson();
    final response = await _request('POST', '$_basePath/$groupId/stops', body: body);
    // Response: { stop: { ... } }
    return GroupStop.fromJson(response['stop'] as Map<String, dynamic>);
  }

  /// Updates an existing drop-off stop.
  /// PATCH /shipment-groups/:id/stops/:stopId
  /// Body: same as addStop (partial update supported)
  Future<GroupStop> updateStop({
    required String groupId,
    required String stopId,
    required GroupStop stop,
  }) async {
    final body = stop.toJson();
    final response = await _request('PATCH', '$_basePath/$groupId/stops/$stopId', body: body);
    // Response: { stop: { ... } }
    return GroupStop.fromJson(response['stop'] as Map<String, dynamic>);
  }

  /// Deletes a drop-off stop from a group order.
  /// DELETE /shipment-groups/:id/stops/:stopId
  Future<void> deleteStop({
    required String groupId,
    required String stopId,
  }) async {
    await _request('DELETE', '$_basePath/$groupId/stops/$stopId');
  }

  /// Gets full details of a group order.
  /// GET /shipment-groups/:id
  /// Response: { shipmentGroup: { ... } }
  Future<ShipmentGroup> getGroup(String groupId) async {
    final response = await _request('GET', '$_basePath/$groupId');
    final group = response['shipmentGroup'] ?? response;
    return ShipmentGroup.fromJson(group as Map<String, dynamic>);
  }

  /// Gets quotes for a group order.
  /// POST /shipment-groups/:id/quotes
  /// Body: { pickupType: 'now'|'scheduled', pickupAt?: ISO8601, couponCode? }
  /// Response: { group: { quotes: [...] } }
  Future<List<GroupQuote>> getQuotes({
    required String groupId,
    required String pickupType, // 'now' or 'scheduled'
    String? pickupAt,
    String? couponCode,
  }) async {
    final body = <String, dynamic>{
      'pickupType': pickupType,
    };
    if (pickupAt != null) body['pickupAt'] = pickupAt;
    if (couponCode != null) body['couponCode'] = couponCode;

    final response = await _request('POST', '$_basePath/$groupId/quotes', body: body);
    final group = response['group'] as Map<String, dynamic>?;
    final quotes = group?['quotes'] as List?;
    return (quotes ?? [])
        .map((e) => GroupQuote.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Accepts a quote for a group order.
  /// POST /shipment-groups/:id/quotes/accept
  /// Body: { vehicleTypeId }
  /// Response: { shipmentGroup: { ... } }
  Future<ShipmentGroup> acceptQuote({
    required String groupId,
    required String vehicleTypeId,
  }) async {
    final body = {
      'vehicleTypeId': vehicleTypeId,
    };
    final response = await _request('POST', '$_basePath/$groupId/quotes/accept', body: body);
    final group = response['shipmentGroup'] ?? response;
    return ShipmentGroup.fromJson(group as Map<String, dynamic>);
  }

  /// Gets real-time tracking for an active group order.
  /// GET /shipment-groups/:id/tracking
  /// Response: { tracking: { ... } }
  Future<GroupTracking> getTracking(String groupId) async {
    final response = await _request('GET', '$_basePath/$groupId/tracking');
    final tracking = response['tracking'] ?? response;
    return GroupTracking.fromJson(tracking as Map<String, dynamic>);
  }

  /// Requests a driver for an accepted-price group order.
  /// POST /shipment-groups/:id/request
  Future<ShipmentGroup> requestDriver(String groupId) async {
    final response = await _request('POST', '$_basePath/$groupId/request');
    final group = response['group'] ?? response;
    return ShipmentGroup.fromJson(group as Map<String, dynamic>);
  }

  /// Withdraws the accepted price for a group order.
  /// POST /shipment-groups/:id/withdraw-price
  Future<ShipmentGroup> withdrawPrice(String groupId) async {
    final response = await _request('POST', '$_basePath/$groupId/withdraw-price');
    final group = response['group'] ?? response;
    return ShipmentGroup.fromJson(group as Map<String, dynamic>);
  }

  /// Updates group order details (e.g., helpersCount).
  /// PATCH /shipment-groups/:id
  Future<ShipmentGroup> updateGroup({
    required String groupId,
    required Map<String, dynamic> body,
  }) async {
    final response = await _request('PATCH', '$_basePath/$groupId', body: body);
    final group = response['group'] ?? response;
    return ShipmentGroup.fromJson(group as Map<String, dynamic>);
  }

  /// Uploads a photo for a specific stop.
  /// PUT /shipment-groups/:id/stops/:stopId/photos
  /// Multipart: file (image)
  /// Response: { photo: { id, url } }
  Future<Map<String, String>> uploadStopPhoto({
    required String groupId,
    required String stopId,
    required List<int> imageBytes,
  }) async {
    final uploadTimeout = const Duration(seconds: 60);
    final response = await AuthService.apiRequest(
      method: 'PUT',
      endpoint: '$_basePath/$groupId/stops/$stopId/photos',
      bytes: imageBytes,
      contentType: 'image/jpeg',
      timeout: uploadTimeout,
    );
    final photo = response['photo'] as Map<String, dynamic>;
    return {
      'photoId': photo['id'].toString(),
      'url': photo['url'] as String,
    };
  }

  /// Cancels a group order.
  /// POST /shipment-groups/:id/cancel
  /// Body: { reason, acceptFee: bool }
  /// Response: { success, message, group?, feeCharged? }
  Future<CancellationResult> cancelGroup({
    required String groupId,
    required String reason,
    bool acceptFee = false,
  }) async {
    final body = {
      'reason': reason,
      'acceptFee': acceptFee,
    };
    try {
      final response = await _request('POST', '$_basePath/$groupId/cancel', body: body);
      return CancellationResult.fromJson(response);
    } on AuthenticatedApiException catch (e) {
      throw ShipmentGroupException(
        code: e.code,
        message: e.message,
        field: e.field,
        statusCode: e.statusCode,
        details: e.details,
      );
    }
  }

  /// Deletes a stop photo.
  /// DELETE /shipment-groups/:id/stops/:stopId/photos/:photoId
  Future<void> deleteStopPhoto({
    required String groupId,
    required String stopId,
    required String photoId,
  }) async {
    await _request('DELETE', '$_basePath/$groupId/stops/$stopId/photos/$photoId');
  }

  /// Deletes a group order draft.
  /// DELETE /shipment-groups/:id
  /// Only works for draft orders (not yet accepted/active).
  Future<void> deleteGroup({
    required String groupId,
  }) async {
    await _request('DELETE', '$_basePath/$groupId');
  }

  /// Reorders stops for a group order.
  /// PUT /shipment-groups/:id/order
  /// Body: { stopIds: [String] } - ordered list of stop IDs
  Future<void> reorderStops({
    required String groupId,
    required List<String> stopIds,
  }) async {
    final body = {'stopIds': stopIds};
    await _request('PUT', '$_basePath/$groupId/order', body: body);
  }

  /// Gets cargo categories for group order stops.
  /// Uses the same catalog endpoint as regular shipments.
  /// GET /catalog
  /// Response: { categories: [...] }
  Future<List<ShipmentCargoCategory>> getCargoCategories() async {
    final ShipmentService shipmentService = ShipmentService();
    final catalog = await shipmentService.getCatalog();
    return catalog.categories;
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    try {
      return await AuthService.apiRequest(
        method: method,
        endpoint: endpoint,
        body: body,
        query: query,
      );
    } on AuthenticatedApiException catch (error) {
      throw ShipmentGroupException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }
}