import 'package:main/models/policy.dart';
import 'package:main/services/auth_service.dart';
import 'package:http/http.dart' as http;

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

class PolicyVerificationResult {
  const PolicyVerificationResult({
    required this.needsAcceptance,
    this.policies,
  });

  final bool needsAcceptance;
  final PoliciesResponse? policies;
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
    } on FormatException catch (_) {
      throw const PoliciesApiException(
        code: 'MALFORMED_RESPONSE',
        message: 'The policies returned by the server were invalid.',
      );
    } on http.ClientException catch (_) {
      throw const PoliciesApiException(
        code: 'NETWORK_ERROR',
        message: 'Network error. Please check your internet connection.',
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
    } on http.ClientException catch (_) {
      throw const PoliciesApiException(
        code: 'NETWORK_ERROR',
        message: 'Network error. Please check your internet connection.',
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
    } on http.ClientException catch (_) {
      throw const PoliciesApiException(
        code: 'NETWORK_ERROR',
        message: 'Network error. Please check your internet connection.',
      );
    }
  }

  Future<PolicyVerificationResult> verifyCurrentUserPolicies() async {
    final me = await getMe();
    final user = me['user'] is Map
        ? Map<String, dynamic>.from(me['user'] as Map)
        : me;
    final needsAcceptance = user['needsPolicyAcceptance'];
    if (needsAcceptance is! bool) {
      throw const PoliciesApiException(
        code: 'MALFORMED_RESPONSE',
        message: 'The policy status returned by the server was invalid.',
      );
    }
    if (!needsAcceptance) {
      return const PolicyVerificationResult(needsAcceptance: false);
    }

    final policies = await getPolicies();
    if (policies.policies.isEmpty) {
      throw const PoliciesApiException(
        code: 'MALFORMED_RESPONSE',
        message: 'No policies were returned for acceptance.',
      );
    }
    return PolicyVerificationResult(
      needsAcceptance: true,
      policies: policies,
    );
  }

  bool isUnauthorized(PoliciesApiException error) =>
      error.statusCode == 401 ||
      error.statusCode == 403 ||
      const {
        'NOT_LOGGED_IN',
        'TOKEN_EXPIRED',
        'INVALID_TOKEN',
        'SESSION_ENDED',
        'ACCOUNT_SUSPENDED',
      }.contains(error.code);
}