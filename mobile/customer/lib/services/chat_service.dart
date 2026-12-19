import 'package:main/models/chat.dart';
import 'package:main/services/auth_service.dart';
import 'package:main/services/shipment_service.dart';

class ChatService {
  Future<ChatSnapshot> getShipmentChat(
    String shipmentId, {
    String? before,
    String? after,
  }) async {
    final response = await _request(
      method: 'GET',
      endpoint: '/shipments/$shipmentId/chat',
      query: _messageQuery(before: before, after: after),
    );
    return ChatSnapshot.fromJson(response);
  }

  Future<ChatMeta> getShipmentChatMeta(String shipmentId) async {
    final shipment = await ShipmentService().getShipment(shipmentId);
    final chat = shipment.chat;
    return ChatMeta.fromJson(chat == null ? const {} : {'chat': chat});
  }

  Future<List<ChatMessage>> getShipmentMessages(
    String shipmentId, {
    String? before,
    String? after,
  }) async {
    return (await getShipmentChat(
      shipmentId,
      before: before,
      after: after,
    )).messages;
  }

  Future<ChatMessage> sendShipmentMessage(
    String shipmentId, {
    required String type,
    String? content,
    double? lat,
    double? lng,
  }) async {
    final body = _messageBody(type: type, content: content, lat: lat, lng: lng);
    final response = await _request(
      method: 'POST',
      endpoint: '/shipments/$shipmentId/chat',
      body: body,
    );
    final msg = response['message'];
    if (msg is Map) return ChatMessage.fromJson(Map<String, dynamic>.from(msg));
    throw const ShipmentApiException(
      code: 'INVALID_RESPONSE',
      message: 'Missing message',
    );
  }

  Future<ChatMessage> uploadShipmentPhoto(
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
    final message = response['message'];
    if (message is Map) {
      return ChatMessage.fromJson(Map<String, dynamic>.from(message));
    }
    throw const ShipmentApiException(
      code: 'INVALID_RESPONSE',
      message: 'Missing uploaded chat photo message.',
    );
  }

  Future<ChatSnapshot> getGroupChat(
    String groupId, {
    String? before,
    String? after,
  }) async {
    final response = await _request(
      method: 'GET',
      endpoint: '/shipment-groups/$groupId/chat',
      query: _messageQuery(before: before, after: after),
    );
    return ChatSnapshot.fromJson(response);
  }

  Future<ChatMeta> getGroupChatMeta(String groupId) async {
    return (await getGroupChat(groupId)).meta;
  }

  Future<List<ChatMessage>> getGroupMessages(
    String groupId, {
    String? before,
    String? after,
  }) async {
    return (await getGroupChat(groupId, before: before, after: after)).messages;
  }

  Future<ChatMessage> sendGroupMessage(
    String groupId, {
    required String type,
    String? content,
    double? lat,
    double? lng,
  }) async {
    final body = _messageBody(type: type, content: content, lat: lat, lng: lng);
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

  Map<String, String> _messageQuery({String? before, String? after}) => {
    ...?(before == null ? null : {'before': before}),
    ...?(after == null ? null : {'after': after}),
  };

  Map<String, dynamic> _messageBody({
    required String type,
    String? content,
    double? lat,
    double? lng,
  }) {
    if (type == 'text' && content != null) return {'text': content};
    if (type == 'location' && lat != null && lng != null) {
      return {
        'location': {'lat': lat, 'lng': lng},
      };
    }
    throw const ShipmentApiException(
      code: 'INVALID_INPUT',
      message: 'Provide text content or complete location coordinates.',
    );
  }
}
