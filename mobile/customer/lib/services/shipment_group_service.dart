import 'package:http/http.dart' as http;

import 'package:main/models/shipment_group.dart';
import 'package:main/services/auth_service.dart';

/// Service for managing group orders (shipment groups)
class ShipmentGroupService {
  ShipmentGroupService({this.client});

  /// HTTP client for testing
  final http.Client? client;

  /// Create a new group order draft
  Future<ShipmentGroup> createGroupOrder({
    required GroupPickup pickup,
    required List<GroupStop> stops,
    String? cargoCategoryId,
    String? cargoDescription,
    bool? isFragile,
    double? weightKg,
    int? helpersCount,
    String? paymentMethod,
    String? farePaidBy,
  }) async {
    final body = {
      'pickup': pickup.toJson(),
      'stops': stops.map((s) => s.toJson()).toList(),
      if (cargoCategoryId != null && cargoCategoryId.trim().isNotEmpty)
        'cargoCategoryId': cargoCategoryId.trim(),
      if (cargoDescription != null && cargoDescription.trim().isNotEmpty)
        'cargoDescription': cargoDescription.trim(),
      if (isFragile != null) 'isFragile': isFragile,
      if (weightKg != null) 'weightKg': weightKg,
      if (helpersCount != null) 'helpersCount': helpersCount,
      if (paymentMethod != null && paymentMethod.trim().isNotEmpty)
        'paymentMethod': paymentMethod.trim(),
      if (farePaidBy != null && farePaidBy.trim().isNotEmpty)
        'farePaidBy': farePaidBy.trim(),
    };

    final response = await _request(
      method: 'POST',
      endpoint: '/shipment-groups',
      body: body,
    );

    return ShipmentGroup.fromResponse(response);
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
  String toString() => 'ShipmentGroupException: $message'
      '${statusCode != null ? ' (status: $statusCode)' : ''}';
}