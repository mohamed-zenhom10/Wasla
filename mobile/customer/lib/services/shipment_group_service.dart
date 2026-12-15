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
  Future<ShipmentGroupListPage> getMyGroups({
    int page = 1,
    String? status,
  }) async {
    final query = <String, String>{'page': page.toString()};
    if (status != null) {
      query['status'] = status;
    }
    final response = await _request('GET', _basePath, query: query);
    return ShipmentGroupListPage.fromJson(response);
  }

  /// Creates a new group order with pickup location and helpers count.
  /// POST /shipment-groups
  /// Body: { pickup: {address, lat, lng, notes?, zoneId?}, helpersCount }
  Future<ShipmentGroup> createGroupOrder({
    required GroupPickup pickup,
    required int helpersCount,
  }) async {
    if (helpersCount < 0 || helpersCount > 10) {
      throw const ShipmentGroupException(
        code: 'INVALID_INPUT',
        field: 'helpersCount',
        message: 'Helpers must be between 0 and 10.',
      );
    }
    final body = {'pickup': pickup.toJson(), 'helpersCount': helpersCount};
    final response = await _request('POST', _basePath, body: body);
    return _groupFromResponse(response);
  }

  /// Adds a drop-off stop to an existing group order.
  /// POST /shipment-groups/:id/stops
  /// Body: documented cargo fields, dropoff, payment fields, and recipient name/phone.
  Future<GroupStop> addStop({
    required String groupId,
    required GroupStop stop,
  }) async {
    final body = stop.toJson();
    final response = await _request(
      'POST',
      '$_basePath/$groupId/stops',
      body: body,
    );
    final group = _groupFromResponse(response);
    if (group.stops.isEmpty) {
      throw const FormatException(
        'Group response did not contain the new stop.',
      );
    }
    return group.stops.last;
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
    final response = await _request(
      'PATCH',
      '$_basePath/$groupId/stops/$stopId',
      body: body,
    );
    final group = _groupFromResponse(response);
    return group.stops.firstWhere(
      (stop) => stop.id == stopId,
      orElse: () => throw const FormatException(
        'Group response did not contain the updated stop.',
      ),
    );
  }

  /// Deletes a drop-off stop from a group order.
  /// DELETE /shipment-groups/:id/stops/:stopId
  Future<ShipmentGroup> deleteStop({
    required String groupId,
    required String stopId,
  }) async {
    final response = await _request(
      'DELETE',
      '$_basePath/$groupId/stops/$stopId',
    );
    return _groupFromResponse(response);
  }

  /// Gets full details of a group order.
  /// GET /shipment-groups/:id
  /// Response: { group: { ... } }
  Future<ShipmentGroup> getGroup(String groupId) async {
    final response = await _request('GET', '$_basePath/$groupId');
    return _groupFromResponse(response);
  }

  /// Gets quotes for a group order.
  /// POST /shipment-groups/:id/quotes
  /// Body: { pickupType: 'now'|'scheduled', pickupAt?: ISO8601, couponCode? }
  /// Response: { group: { quotes: [...] } }
  Future<ShipmentGroup> getQuotes({
    required String groupId,
    required String pickupType, // 'now' or 'scheduled'
    String? pickupAt,
    String? couponCode,
    ShipmentGroup? currentGroup,
  }) async {
    if (pickupType != 'now' && pickupType != 'scheduled') {
      throw const ShipmentGroupException(
        code: 'INVALID_INPUT',
        field: 'pickupType',
        message: 'Choose now or scheduled pickup.',
      );
    }
    if (pickupType == 'scheduled') {
      final scheduledAt = DateTime.tryParse(pickupAt ?? '');
      if (scheduledAt == null) {
        throw const ShipmentGroupException(
          code: 'INVALID_INPUT',
          field: 'pickupAt',
          message: 'Choose a scheduled pickup date and time.',
        );
      }
      final now = DateTime.now();
      if (scheduledAt.isBefore(now.add(const Duration(minutes: 30)))) {
        throw const ShipmentGroupException(
          code: 'INVALID_INPUT',
          field: 'pickupAt',
          message: 'Choose a pickup time at least 30 minutes from now.',
        );
      }
      if (scheduledAt.isAfter(now.add(const Duration(days: 30)))) {
        throw const ShipmentGroupException(
          code: 'INVALID_INPUT',
          field: 'pickupAt',
          message: 'Scheduled pickup must be within the next 30 days.',
        );
      }
    }
    final current = currentGroup ?? await getGroup(groupId);
    if (current.stops.length < 2) {
      throw const ShipmentGroupException(
        code: 'GROUP_TOO_SMALL',
        field: 'stops',
        message: 'A group order needs at least two stops.',
      );
    }
    final missingPhotos = current.stops.where((stop) => stop.photos.isEmpty);
    if (missingPhotos.isNotEmpty) {
      throw ShipmentGroupException(
        code: 'PHOTO_REQUIRED',
        field: 'photos',
        details: {'stopId': missingPhotos.first.id},
        message:
            'Add at least one photo to every stop before requesting quotes.',
      );
    }
    final body = <String, dynamic>{'pickupType': pickupType};
    if (pickupType == 'scheduled') body['pickupAt'] = pickupAt;
    if (couponCode != null && couponCode.trim().isNotEmpty) {
      body['couponCode'] = couponCode.trim();
    }

    final response = await _request(
      'POST',
      '$_basePath/$groupId/quotes',
      body: body,
    );
    return _groupFromResponse(response);
  }

  /// Accepts a quote for a group order.
  /// POST /shipment-groups/:id/quotes/accept
  /// Body: { vehicleTypeId }
  /// Response: { group: { ... } }
  Future<ShipmentGroup> acceptQuote({
    required String groupId,
    required String vehicleTypeId,
  }) async {
    final body = {'vehicleTypeId': vehicleTypeId};
    final response = await _request(
      'POST',
      '$_basePath/$groupId/quotes/accept',
      body: body,
    );
    return _groupFromResponse(response);
  }

  /// Gets real-time tracking for an active group order.
  /// GET /shipment-groups/:id/tracking
  /// Response: { tracking: { ... } }
  Future<GroupTracking> getTracking(String groupId) async {
    final response = await _request('GET', '$_basePath/$groupId/tracking');
    return GroupTracking.fromJson(response);
  }

  /// Requests a driver for an accepted-price group order.
  /// POST /shipment-groups/:id/request
  Future<ShipmentGroup> requestDriver(String groupId) async {
    final response = await _request('POST', '$_basePath/$groupId/request');
    return _groupFromResponse(response);
  }

  /// Withdraws the accepted price for a group order.
  /// POST /shipment-groups/:id/withdraw-price
  Future<ShipmentGroup> withdrawPrice(String groupId) async {
    final response = await _request(
      'POST',
      '$_basePath/$groupId/withdraw-price',
    );
    return _groupFromResponse(response);
  }

  /// Updates group order details (e.g., helpersCount).
  /// PATCH /shipment-groups/:id
  Future<ShipmentGroup> updateGroup({
    required String groupId,
    required Map<String, dynamic> body,
  }) async {
    final response = await _request('PATCH', '$_basePath/$groupId', body: body);
    return _groupFromResponse(response);
  }

  /// Uploads raw photo bytes for a specific stop.
  Future<GroupStopPhoto> uploadStopPhoto({
    required String groupId,
    required String stopId,
    required List<int> imageBytes,
    required String contentType,
    required int currentPhotoCount,
  }) async {
    if (currentPhotoCount >= 10) {
      throw const ShipmentGroupException(
        code: 'TOO_MANY_PHOTOS',
        field: 'photos',
        message: 'A stop can have up to 10 photos.',
      );
    }
    if (!const {
      'image/jpeg',
      'image/png',
      'image/webp',
    }.contains(contentType.toLowerCase())) {
      throw const ShipmentGroupException(
        code: 'UNSUPPORTED_IMAGE',
        field: 'photos',
        message: 'Choose a JPEG, PNG, or WebP image.',
      );
    }
    if (imageBytes.isEmpty || imageBytes.length > 5 * 1024 * 1024) {
      throw const ShipmentGroupException(
        code: 'TOO_LARGE',
        field: 'photos',
        message: 'Each photo must be smaller than 5 MB.',
      );
    }
    final response = await _request(
      'PUT',
      '$_basePath/$groupId/stops/$stopId/photos',
      bytes: imageBytes,
      contentType: contentType.toLowerCase(),
      timeout: const Duration(seconds: 60),
    );
    final group = _groupFromResponse(response);
    final stop = group.stops.firstWhere(
      (item) => item.id == stopId,
      orElse: () => throw const FormatException(
        'Group response did not contain the updated stop.',
      ),
    );
    if (stop.photos.isEmpty) {
      throw const FormatException(
        'Group response did not contain the uploaded photo.',
      );
    }
    return stop.photos.last;
  }

  /// Cancels a group order. Fee acceptance must follow explicit confirmation.
  Future<ShipmentGroup> cancelGroup({
    required String groupId,
    String? reason,
    bool acceptFee = false,
  }) async {
    final body = <String, dynamic>{};
    if (reason != null && reason.trim().isNotEmpty) {
      body['reason'] = reason.trim();
    }
    if (acceptFee) body['acceptFee'] = true;
    final response = await _request(
      'POST',
      '$_basePath/$groupId/cancel',
      body: body.isEmpty ? null : body,
    );
    return _groupFromResponse(response);
  }

  /// Deletes a stop photo.
  /// DELETE /shipment-groups/:id/stops/:stopId/photos/:photoId
  Future<GroupStop> deleteStopPhoto({
    required String groupId,
    required String stopId,
    required String photoId,
  }) async {
    final response = await _request(
      'DELETE',
      '$_basePath/$groupId/stops/$stopId/photos/$photoId',
    );
    final group = _groupFromResponse(response);
    return group.stops.firstWhere(
      (stop) => stop.id == stopId,
      orElse: () => throw const FormatException(
        'Group response did not contain the updated stop.',
      ),
    );
  }

  /// Reorders stops for a group order.
  /// PUT /shipment-groups/:id/order
  /// Body: { stopIds: [String] } - ordered list of stop IDs
  Future<ShipmentGroup> reorderStops({
    required String groupId,
    required List<String> stopIds,
  }) async {
    final body = {'stopIds': stopIds};
    final response = await _request(
      'PUT',
      '$_basePath/$groupId/order',
      body: body,
    );
    return _groupFromResponse(response);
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
    List<int>? bytes,
    String? contentType,
    Duration? timeout,
  }) async {
    try {
      return await AuthService.apiRequest(
        method: method,
        endpoint: endpoint,
        body: body,
        query: query,
        bytes: bytes,
        contentType: contentType,
        timeout: timeout,
      );
    } on AuthenticatedApiException catch (error) {
      throw ShipmentGroupException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details?['details'] is Map
            ? Map<String, dynamic>.from(error.details!['details'] as Map)
            : error.details,
      );
    }
  }

  ShipmentGroup _groupFromResponse(Map<String, dynamic> response) {
    final group = response['group'];
    if (group is! Map) {
      throw const FormatException('Group API response is missing group data.');
    }
    return ShipmentGroup.fromJson(Map<String, dynamic>.from(group));
  }
}
