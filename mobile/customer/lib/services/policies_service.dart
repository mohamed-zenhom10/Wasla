import 'package:main/models/policy.dart';
import 'package:main/services/auth_service.dart';

class PoliciesApiException implements Exception {
  const PoliciesApiException({
    required this.code,
    required this.message,
    this.field,
    this.statusCode,
    this.details,
  });

  final String code;
  final String message;
  final String? field;
  final int? statusCode;
  final Map<String, dynamic>? details;

  @override
  String toString() => message;
}

class PoliciesService {
  /// Fetches all policies (public endpoint, no authentication required)
  Future<PoliciesResponse> getPolicies() async {
    try {
      final response = await AuthService.apiRequest(
        method: 'GET',
        endpoint: '/policies',
        authenticated: false,
      );
      return PoliciesResponse.fromJson(response);
    } on AuthenticatedApiException catch (error) {
      throw PoliciesApiException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }

  /// Gets the current user's profile including needsPolicyAcceptance flag
  /// This is an authenticated endpoint
  Future<Map<String, dynamic>> getMe() async {
    try {
      final response = await AuthService.apiRequest(
        method: 'GET',
        endpoint: '/me',
      );
      return response;
    } on AuthenticatedApiException catch (error) {
      throw PoliciesApiException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }

  /// Accepts the current policies version
  /// Returns the updated user profile with needsPolicyAcceptance: false
  Future<Map<String, dynamic>> acceptPolicies() async {
    try {
      final response = await AuthService.apiRequest(
        method: 'POST',
        endpoint: '/me/accept-policies',
      );
      return response;
    } on AuthenticatedApiException catch (error) {
      throw PoliciesApiException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }
}