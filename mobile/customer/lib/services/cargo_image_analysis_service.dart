import 'dart:async';

import 'package:main/services/auth_service.dart';
import 'package:main/services/cargo_order_service.dart';

class CargoImageAnalysisService {
  static const _requestTimeout = Duration(seconds: 95);
  static const _vehicleTypeCodes = [
    'small_pickup',
    'quarter_truck',
    'jumbo',
    'heavy_truck',
  ];

  /// Rate limiting: maximum 10 requests per minute
  static const _maxRequestsPerMinute = 10;
  static final List<DateTime> _requestTimestamps = [];

  Future<CargoAiAnalysis> analyze({
    required List<int> imageBytes,
    required String contentType,
  }) async {
    _enforceRateLimit();

    if (imageBytes.isEmpty) {
      throw const CargoAnalysisException(
        code: 'INVALID_IMAGE',
        message: 'Choose a non-empty cargo photo.',
      );
    }
    if (imageBytes.length > 5 * 1024 * 1024) {
      throw const CargoAnalysisException(
        code: 'IMAGE_TOO_LARGE',
        message: 'Image size exceeds 5MB limit. Please compress the image.',
      );
    }

    final normalizedContentType = contentType.trim().toLowerCase();
    if (!const {
      'image/jpeg',
      'image/png',
      'image/webp',
    }.contains(normalizedContentType)) {
      throw const CargoAnalysisException(
        code: 'INVALID_CONTENT_TYPE',
        message: 'Choose a JPEG, PNG, or WebP cargo photo.',
      );
    }

    final response = await AuthService.apiRequest(
      method: 'POST',
      endpoint: '/ai/cargo/analyze',
      bytes: imageBytes,
      contentType: normalizedContentType,
      timeout: _requestTimeout,
    );

    _recordRequest();

    return _parseResponse(response);
  }

  /// Enforce rate limiting - max 10 requests per minute
  void _enforceRateLimit() {
    final now = DateTime.now();
    final oneMinuteAgo = now.subtract(const Duration(minutes: 1));

    // Remove timestamps older than 1 minute
    _requestTimestamps.removeWhere((ts) => ts.isBefore(oneMinuteAgo));

    if (_requestTimestamps.length >= _maxRequestsPerMinute) {
      // Calculate wait time until oldest request expires
      final oldest = _requestTimestamps.first;
      final waitTime = oldest.add(const Duration(minutes: 1)).difference(now);
      throw CargoAnalysisException(
        code: 'RATE_LIMIT_EXCEEDED',
        message:
            'Too many analysis requests. Please wait ${waitTime.inSeconds + 1} seconds before trying again.',
      );
    }
  }

  /// Record a successful request timestamp
  void _recordRequest() {
    _requestTimestamps.add(DateTime.now());
  }

  CargoAiAnalysis _parseResponse(Map<String, dynamic> response) {
    final rawProducts = response['products'];
    if (rawProducts is! List) {
      throw const CargoAnalysisException(
        code: 'INVALID_RESPONSE',
        message: 'Image analysis response is missing products.',
      );
    }
    if (rawProducts.any((product) => product is! Map)) {
      throw const CargoAnalysisException(
        code: 'INVALID_RESPONSE',
        message: 'Image analysis contains an invalid cargo item.',
      );
    }
    final products = <CargoAiProduct>[];
    for (final product in rawProducts) {
      try {
        products.add(
          CargoAiProduct.fromJson(Map<String, dynamic>.from(product as Map)),
        );
      } on FormatException {
        throw const CargoAnalysisException(
          code: 'INVALID_RESPONSE',
          message: 'Image analysis contains an invalid cargo item.',
        );
      }
    }
    if (products.isEmpty) {
      throw const CargoAnalysisException(
        code: 'NO_ITEMS_DETECTED',
        message: 'No cargo items were detected in this image.',
      );
    }
    final recommendedVehicleTypeCode =
        response['recommended_vehicle_type_code'];
    if (recommendedVehicleTypeCode is! String ||
        !_vehicleTypeCodes.contains(recommendedVehicleTypeCode)) {
      throw const CargoAnalysisException(
        code: 'INVALID_RESPONSE',
        message:
            'Image analysis response is missing a valid recommended vehicle.',
      );
    }
    return CargoAiAnalysis(
      products: products,
      recommendedVehicleTypeCode: recommendedVehicleTypeCode,
    );
  }
}

/// Custom exception for cargo analysis errors
class CargoAnalysisException implements Exception {
  const CargoAnalysisException({required this.code, required this.message});

  final String code;
  final String message;

  @override
  String toString() => message;
}
