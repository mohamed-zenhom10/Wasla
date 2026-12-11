import 'package:http/http.dart' as http;

import 'package:main/models/shipment_group.dart';
import 'package:main/services/auth_service.dart';

/// Service for managing group orders (shipment groups)
class ShipmentGroupService {
  ShipmentGroupService({this.client});

  /// HTTP client for testing
  final http.Client? client;

  /// Create a new group order draft
  /// POST /shipment-groups with common pickup info and helpers count only
  /// Stops are added separately via POST /shipment-groups/:id/stops
  Future<ShipmentGroup> createGroupOrder({
    required GroupPickup pickup,
    int? helpersCount,
    String? paymentMethod,
    String? farePaidBy,
  }) async {
    final body = {
      'pickup': pickup.toJson(),
      if (helpersCount != null) 'helpersCount': helpersCount,
      if (paymentMethod?.trim().isNotEmpty == true)
        'paymentMethod': paymentMethod!.trim(),
      if (farePaidBy?.trim().isNotEmpty == true)
        'farePaidBy': farePaidBy!.trim(),
    };

    final response = await _request(
      method: 'POST',
      endpoint: '/shipment-groups',
      body: body,
    );

    return ShipmentGroup.fromResponse(response);
  }

  /// Add a stop to an existing group order
  Future<GroupStop> addStop(
    String groupId, {
    required String address,
    required double latitude,
    required double longitude,
    String? notes,
    required int sequence,
    // Stop-specific cargo fields
    String? cargoCategoryId,
    String? sizeOptionId,
    String? cargoDescription,
    int? itemCount,
    bool? isFragile,
    double? weightKg,
    String? dropoffAddress,
    double? dropoffLatitude,
    double? dropoffLongitude,
    String? paymentMethod,
    String? farePaidBy,
    String? recipientName,
    String? recipientPhone,
    List<String>? photos,
  }) async {
    final body = <String, dynamic>{
      'address': address,
      'lat': latitude,
      'lng': longitude,
      'sequence': sequence,
      if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
      if (cargoCategoryId?.trim().isNotEmpty == true)
        'cargoCategoryId': cargoCategoryId!.trim(),
      if (sizeOptionId?.trim().isNotEmpty == true)
        'sizeOptionId': sizeOptionId!.trim(),
      if (cargoDescription?.trim().isNotEmpty == true)
        'cargoDescription': cargoDescription!.trim(),
      if (itemCount != null) 'itemCount': itemCount,
      if (isFragile != null) 'isFragile': isFragile,
      if (weightKg != null) 'weightKg': weightKg,
      if (dropoffAddress?.trim().isNotEmpty == true)
        'dropoffAddress': dropoffAddress!.trim(),
      if (dropoffLatitude != null) 'dropoffLat': dropoffLatitude,
      if (dropoffLongitude != null) 'dropoffLng': dropoffLongitude,
      if (paymentMethod?.trim().isNotEmpty == true)
        'paymentMethod': paymentMethod!.trim(),
      if (farePaidBy?.trim().isNotEmpty == true)
        'farePaidBy': farePaidBy!.trim(),
      if (recipientName?.trim().isNotEmpty == true)
        'recipientName': recipientName!.trim(),
      if (recipientPhone?.trim().isNotEmpty == true)
        'recipientPhone': recipientPhone!.trim(),
      if (photos != null && photos.isNotEmpty) 'photos': photos,
    };

    final response = await _request(
      method: 'POST',
      endpoint: '/shipment-groups/$groupId/stops',
      body: body,
    );

    return GroupStop.fromJson(response['stop'] as Map<String, dynamic>);
  }

  /// Update a stop in an existing group order
  Future<GroupStop> updateStop(
    String groupId,
    String stopId, {
    String? address,
    double? latitude,
    double? longitude,
    String? notes,
    // Stop-specific cargo fields
    String? cargoCategoryId,
    String? sizeOptionId,
    String? cargoDescription,
    int? itemCount,
    bool? isFragile,
    double? weightKg,
    String? dropoffAddress,
    double? dropoffLatitude,
    double? dropoffLongitude,
    String? paymentMethod,
    String? farePaidBy,
    String? recipientName,
    String? recipientPhone,
    List<String>? photos,
  }) async {
    final body = <String, dynamic>{};
    if (address != null && address.trim().isNotEmpty) {
      body['address'] = address.trim();
    }
    if (latitude != null) {
      body['lat'] = latitude;
    }
    if (longitude != null) {
      body['lng'] = longitude;
    }
    if (notes != null && notes.trim().isNotEmpty) {
      body['notes'] = notes.trim();
    }
    if (cargoCategoryId != null && cargoCategoryId.trim().isNotEmpty) {
      body['cargoCategoryId'] = cargoCategoryId.trim();
    }
    if (sizeOptionId != null && sizeOptionId.trim().isNotEmpty) {
      body['sizeOptionId'] = sizeOptionId.trim();
    }
    if (cargoDescription != null && cargoDescription.trim().isNotEmpty) {
      body['cargoDescription'] = cargoDescription.trim();
    }
    if (itemCount != null) {
      body['itemCount'] = itemCount;
    }
    if (isFragile != null) {
      body['isFragile'] = isFragile;
    }
    if (weightKg != null) {
      body['weightKg'] = weightKg;
    }
    if (dropoffAddress != null && dropoffAddress.trim().isNotEmpty) {
      body['dropoffAddress'] = dropoffAddress.trim();
    }
    if (dropoffLatitude != null) {
      body['dropoffLat'] = dropoffLatitude;
    }
    if (dropoffLongitude != null) {
      body['dropoffLng'] = dropoffLongitude;
    }
    if (paymentMethod != null && paymentMethod.trim().isNotEmpty) {
      body['paymentMethod'] = paymentMethod.trim();
    }
    if (farePaidBy != null && farePaidBy.trim().isNotEmpty) {
      body['farePaidBy'] = farePaidBy.trim();
    }
    if (recipientName != null && recipientName.trim().isNotEmpty) {
      body['recipientName'] = recipientName.trim();
    }
    if (recipientPhone != null && recipientPhone.trim().isNotEmpty) {
      body['recipientPhone'] = recipientPhone.trim();
    }
    if (photos != null && photos.isNotEmpty) {
      body['photos'] = photos;
    }

    final response = await _request(
      method: 'PUT',
      endpoint: '/shipment-groups/$groupId/stops/$stopId',
      body: body,
    );

    return GroupStop.fromJson(response['stop'] as Map<String, dynamic>);
  }

  /// Remove a stop from an existing group order
  Future<void> removeStop(String groupId, String stopId) async {
    await _request(
      method: 'DELETE',
      endpoint: '/shipment-groups/$groupId/stops/$stopId',
    );
  }

  /// Reorder stops in an existing group order
  /// Persists the new sequence via PUT /shipment-groups/:id/order
  Future<void> reorderStops(
    String groupId,
    List<String> stopIds,
  ) async {
    final body = {'stopIds': stopIds};
    await _request(
      method: 'PUT',
      endpoint: '/shipment-groups/$groupId/order',
      body: body,
    );
  }

  /// Upload a photo for a stop
  /// PUT /shipment-groups/:id/stops/:stopId/photos
  Future<GroupStop> uploadStopPhoto(
    String groupId,
    String stopId,
    String photoUrl,
  ) async {
    final body = {'photoUrl': photoUrl};
    final response = await _request(
      method: 'PUT',
      endpoint: '/shipment-groups/$groupId/stops/$stopId/photos',
      body: body,
    );
    return GroupStop.fromJson(response['stop'] as Map<String, dynamic>);
  }

  /// Delete a photo from a stop
  /// DELETE /shipment-groups/:id/stops/:stopId/photos?photoUrl=...
  Future<GroupStop> deleteStopPhoto(
    String groupId,
    String stopId,
    String photoUrl,
  ) async {
    final query = {'photoUrl': photoUrl};
    final response = await _request(
      method: 'DELETE',
      endpoint: '/shipment-groups/$groupId/stops/$stopId/photos',
      query: query,
    );
    return GroupStop.fromJson(response['stop'] as Map<String, dynamic>);
  }

  /// Get all group orders for the current user (paginated)
  Future<ShipmentGroupPage> getMyGroups({int page = 1}) async {
    final response = await _request(
      method: 'GET',
      endpoint: '/shipment-groups',
      query: {'page': '$page'},
    );

    return ShipmentGroupPage.fromJson(response);
  }

  /// Get a specific group order by ID
  Future<ShipmentGroup> getGroup(String groupId) async {
    final response = await _request(
      method: 'GET',
      endpoint: '/shipment-groups/$groupId',
    );

    return ShipmentGroup.fromResponse(response);
  }

  /// Get quotes for a group order
  Future<List<GroupQuote>> getQuotes(String groupId) async {
    final response = await _request(
      method: 'GET',
      endpoint: '/shipment-groups/$groupId/quotes',
    );

    final quotes = response['quotes'] as List? ?? const [];
    return quotes
        .whereType<Map>()
        .map((item) => GroupQuote.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  /// Accept a quote for a group order
  Future<ShipmentGroup> acceptQuote(String groupId, String quoteId) async {
    final response = await _request(
      method: 'POST',
      endpoint: '/shipment-groups/$groupId/quotes/$quoteId/accept',
      body: {},
    );

    return ShipmentGroup.fromResponse(response);
  }

  /// Get tracking information for a group order
  Future<GroupTracking> getTracking(String groupId) async {
    final response = await _request(
      method: 'GET',
      endpoint: '/shipment-groups/$groupId/tracking',
    );

    return GroupTracking.fromJson(response);
  }

  /// Preview cancellation (check fees without cancelling)
  Future<CancellationPreview> previewCancellation(String groupId) async {
    final response = await _request(
      method: 'POST',
      endpoint: '/shipment-groups/$groupId/cancellation/preview',
      body: {},
    );

    return CancellationPreview.fromJson(response);
  }

  /// Cancel a group order
  Future<CancellationResult> cancelGroup(String groupId, {String? reason}) async {
    final body = <String, dynamic>{};
    if (reason != null && reason.trim().isNotEmpty) {
      body['reason'] = reason.trim();
    }

    final response = await _request(
      method: 'POST',
      endpoint: '/shipment-groups/$groupId/cancel',
      body: body.isEmpty ? null : body,
    );

    return CancellationResult.fromJson(response);
  }

  Future<Map<String, dynamic>> _request({
    required String method,
    required String endpoint,
    Map<String, dynamic>? body,
    List<int>? bytes,
    String? contentType,
    Map<String, String>? query,
    bool authenticated = true,
    Duration? timeout,
  }) async {
    try {
      return await AuthService.apiRequest(
        method: method,
        endpoint: endpoint,
        body: body,
        bytes: bytes,
        contentType: contentType,
        query: query,
        authenticated: authenticated,
        timeout: timeout,
      );
    } on AuthenticatedApiException catch (error) {
      throw ShipmentGroupException(
        error.message,
        statusCode: error.statusCode,
      );
    }
  }
}

/// Exception class for ShipmentGroupService errors
class ShipmentGroupException implements Exception {
  const ShipmentGroupException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}