class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderType,
    required this.messageType,
    this.content,
    this.imageUrl,
    this.lat,
    this.lng,
    required this.createdAt,
    this.readByDriver = false,
    this.readByCustomer = false,
  });

  final String id;
  final String senderType; // 'customer' | 'driver'
  final String messageType; // 'text' | 'location' | 'image'
  final String? content;
  final String? imageUrl;
  final double? lat;
  final double? lng;
  final DateTime createdAt;
  final bool readByDriver;
  final bool readByCustomer;

  bool get isCustomer => senderType == 'customer';

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final location = json['location'] is Map
        ? Map<String, dynamic>.from(json['location'] as Map)
        : const <String, dynamic>{};
    final latitude = location['lat'] ?? json['lat'];
    final longitude = location['lng'] ?? json['lng'];
    return ChatMessage(
      id: json['id']?.toString() ?? '',
      senderType: (json['from'] ?? json['senderType'] ?? '').toString(),
      messageType: (json['type'] ?? json['messageType'] ?? 'text').toString(),
      content: (json['text'] ?? json['content'])?.toString(),
      imageUrl: (json['photoUrl'] ?? json['imageUrl'])?.toString(),
      lat: (latitude as num?)?.toDouble(),
      lng: (longitude as num?)?.toDouble(),
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      readByDriver: json['readByDriver'] == true,
      readByCustomer: json['readByCustomer'] == true || json['readAt'] != null,
    );
  }
}

class ChatMeta {
  const ChatMeta({
    required this.chatId,
    this.shipmentId,
    this.groupId,
    this.isClosed = false,
    this.closedReason,
    this.unreadCount = 0,
  });

  final String chatId;
  final String? shipmentId;
  final String? groupId;
  final bool isClosed;
  final String? closedReason;
  final int unreadCount;

  factory ChatMeta.fromJson(Map<String, dynamic> json) {
    final chat = json['chat'] is Map
        ? Map<String, dynamic>.from(json['chat'] as Map)
        : json;
    return ChatMeta(
      chatId: chat['id']?.toString() ?? json['chatId']?.toString() ?? '',
      shipmentId:
          chat['shipmentId']?.toString() ?? json['shipmentId']?.toString(),
      groupId:
          chat['shipmentGroupId']?.toString() ??
          json['shipmentGroupId']?.toString(),
      isClosed:
          chat['isClosed'] == true ||
          chat['open'] == false ||
          json['isClosed'] == true ||
          json['open'] == false,
      closedReason:
          chat['closedReason']?.toString() ?? json['closedReason']?.toString(),
      unreadCount:
          (chat['unreadMessages'] as num?)?.toInt() ??
          (json['unreadMessages'] as num?)?.toInt() ??
          0,
    );
  }
}

class ChatSnapshot {
  const ChatSnapshot({
    required this.meta,
    required this.messages,
    required this.hasMore,
  });

  final ChatMeta meta;
  final List<ChatMessage> messages;
  final bool hasMore;

  factory ChatSnapshot.fromJson(Map<String, dynamic> json) {
    final rawMessages = json['messages'];
    if (rawMessages is! List) {
      throw const FormatException('Chat response is missing messages.');
    }
    return ChatSnapshot(
      meta: ChatMeta.fromJson(json),
      messages: rawMessages
          .whereType<Map>()
          .map(
            (message) =>
                ChatMessage.fromJson(Map<String, dynamic>.from(message)),
          )
          .toList(),
      hasMore: json['hasMore'] == true,
    );
  }
}
