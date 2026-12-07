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

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id']?.toString() ?? '',
    senderType: json['senderType']?.toString() ?? '',
    messageType: json['messageType']?.toString() ?? 'text',
    content: json['content']?.toString(),
    imageUrl: json['imageUrl']?.toString(),
    lat: (json['lat'] as num?)?.toDouble(),
    lng: (json['lng'] as num?)?.toDouble(),
    createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
    readByDriver: json['readByDriver'] == true,
    readByCustomer: json['readByCustomer'] == true,
  );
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
    final chat = json['chat'] is Map ? Map<String, dynamic>.from(json['chat'] as Map) : json;
    return ChatMeta(
      chatId: chat['id']?.toString() ?? json['chatId']?.toString() ?? '',
      shipmentId: chat['shipmentId']?.toString() ?? json['shipmentId']?.toString(),
      groupId: chat['shipmentGroupId']?.toString() ?? json['shipmentGroupId']?.toString(),
      isClosed: chat['isClosed'] == true || json['isClosed'] == true,
      closedReason: chat['closedReason']?.toString() ?? json['closedReason']?.toString(),
      unreadCount: (chat['unreadMessages'] as num?)?.toInt() ?? (json['unreadMessages'] as num?)?.toInt() ?? 0,
    );
  }
}