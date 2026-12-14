import 'package:main/models/chat.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/shipment_service.dart';

class ChatService {
  Future<ChatMeta> getShipmentChatMeta(String shipmentId) async {
    final response = await _request(
      method: 'GET',
      endpoint: '/shipments/$shipmentId/chat',
    );
    return ChatMeta.fromJson(response);
  }

  Future<List<ChatMessage>> getShipmentMessages(
    String shipmentId, {
    String? before,
    String? after,
    int limit = 50,
  }) async {
    final query = <String, String>{};
    if (before != null) query['before'] = before;
    if (after != null) query['after'] = after;
    final response = await _request(
      method: 'GET',
      endpoint: '/shipments/$shipmentId/chat/messages',
      query: query,
    );
    final list = response['messages'] as List? ?? const [];
    return list
        .whereType<Map>()
        .map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<ChatMessage> sendShipmentMessage(
    String shipmentId, {
    required String type,
    String? content,
    double? lat,
    double? lng,
  }) async {
    final body = <String, dynamic>{'type': type};
    if (content != null) body['content'] = content;
    if (lat != null) body['lat'] = lat;
    if (lng != null) body['lng'] = lng;
    final response = await _request(
      method: 'POST',
      endpoint: '/shipments/$shipmentId/chat/messages',
      body: body,
    );
    final msg = response['message'];
    if (msg is Map) return ChatMessage.fromJson(Map<String, dynamic>.from(msg));
    throw const ShipmentApiException(
      code: 'INVALID_RESPONSE',
      message: 'Missing message',
    );
  }

  Future<String> uploadShipmentPhoto(
    String shipmentId,
    List<int> bytes,
    String contentType,
  ) async {
    final response = await _request(
      method: 'PUT',
      endpoint: '/shipments/$shipmentId/chat/photo',
      bytes: bytes,
      contentType: contentType,
    );
    return response['url']?.toString() ?? '';
  }

  Future<void> markShipmentRead(String shipmentId) async {
    await _request(
      method: 'POST',
      endpoint: '/shipments/$shipmentId/chat/read',
    );
  }

  // Group chat
  Future<ChatMeta> getGroupChatMeta(String groupId) async {
    final response = await _request(
      method: 'GET',
      endpoint: '/shipment-groups/$groupId/chat',
    );
    return ChatMeta.fromJson(response);
  }

  Future<List<ChatMessage>> getGroupMessages(
    String groupId, {
    String? before,
    String? after,
    int limit = 50,
  }) async {
    final query = <String, String>{'limit': '$limit'};
    if (before != null) query['before'] = before;
    if (after != null) query['after'] = after;
    final response = await _request(
      method: 'GET',
      endpoint: '/shipment-groups/$groupId/chat',
      query: query,
    );
    final list = response['messages'] as List? ?? const [];
    return list
        .whereType<Map>()
        .map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<ChatMessage> sendGroupMessage(
    String groupId, {
    required String type,
    String? content,
    double? lat,
    double? lng,
  }) async {
    final body = <String, dynamic>{
      'type': type,
      ...?content != null ? {'text': content} : null,
      ...?lat != null ? {'lat': lat} : null,
      ...?lng != null ? {'lng': lng} : null,
    };
    final response = await _request(
      method: 'POST',
      endpoint: '/shipment-groups/$groupId/chat',
      body: body,
    );
    final msg = response['message'];
    if (msg is Map) return ChatMessage.fromJson(Map<String, dynamic>.from(msg));
    throw const ShipmentApiException(
      code: 'INVALID_RESPONSE',
      message: 'Missing message',
    );
  }

  Future<ChatMessage> uploadGroupPhoto(
    String groupId,
    List<int> bytes,
    String contentType,
  ) async {
    final response = await _request(
      method: 'PUT',
      endpoint: '/shipment-groups/$groupId/chat/photo',
      bytes: bytes,
      contentType: contentType,
    );
    final message = response['message'];
    if (message is Map) {
      return ChatMessage.fromJson(Map<String, dynamic>.from(message));
    }
    throw const ShipmentApiException(
      code: 'INVALID_RESPONSE',
      message: 'Missing uploaded chat photo message.',
    );
  }

  Future<Map<String, dynamic>> _request({
    required String method,
    required String endpoint,
    Map<String, dynamic>? body,
    List<int>? bytes,
    String? contentType,
    Map<String, String>? query,
  }) async {
    try {
      return await AuthService.apiRequest(
        method: method,
        endpoint: endpoint,
        body: body,
        bytes: bytes,
        contentType: contentType,
        query: query,
      );
    } on AuthenticatedApiException catch (error) {
      throw ShipmentApiException(
        code: error.code,
        message: error.message,
        field: error.field,
        statusCode: error.statusCode,
        details: error.details,
      );
    }
  }
}
