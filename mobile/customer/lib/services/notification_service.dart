import 'package:main/models/notification.dart';
import 'package:main/services/auth_service.dart';

class NotificationApiException implements Exception {
  const NotificationApiException({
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

class NotificationService {
  /// Gets the unread notification count
  Future<UnreadCount> getUnreadCount() async {
    try {
      final response = await AuthService.apiRequest(
        method: 'GET',
        endpoint: '/me/notifications/unread-count',
      );
      return UnreadCount.fromJson(response);
    } on AuthenticatedApiException catch (error) {
      throw NotificationApiException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }

  /// Gets paginated notifications list
  Future<NotificationPage> getNotifications({int page = 1}) async {
    if (page < 1) {
      throw const NotificationApiException(
        code: 'INVALID_INPUT',
        message: 'Page must be >= 1.',
      );
    }
    try {
      final response = await AuthService.apiRequest(
        method: 'GET',
        endpoint: '/me/notifications',
        query: {'page': '$page'},
      );
      return NotificationPage.fromJson(response);
    } on AuthenticatedApiException catch (error) {
      throw NotificationApiException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }

  /// Marks a notification as read
  Future<void> markAsRead(String notificationId) async {
    try {
      await AuthService.apiRequest(
        method: 'POST',
        endpoint: '/me/notifications/$notificationId/read',
      );
    } on AuthenticatedApiException catch (error) {
      throw NotificationApiException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }

  /// Marks all notifications as read
  Future<void> markAllAsRead() async {
    try {
      await AuthService.apiRequest(
        method: 'POST',
        endpoint: '/me/notifications/read-all',
      );
    } on AuthenticatedApiException catch (error) {
      throw NotificationApiException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }
}