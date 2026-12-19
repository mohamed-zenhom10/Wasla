class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.data = const {},
    required this.read,
    required this.createdAt,
  });

  final String id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final bool read;
  final DateTime createdAt;

  factory NotificationItem.fromJson(Map<String, dynamic> json) =>
      NotificationItem(
        id: json['id']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        data: json['data'] is Map
            ? Map<String, dynamic>.from(json['data'] as Map)
            : <String, dynamic>{},
        read: json['readAt'] != null || json['read'] == true,
        createdAt:
            DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'title': title,
    'body': body,
    'data': data,
    'read': read,
    'createdAt': createdAt.toIso8601String(),
  };
}

class NotificationPage {
  const NotificationPage({
    required this.notifications,
    required this.page,
    required this.hasMore,
    required this.unreadCount,
  });

  final List<NotificationItem> notifications;
  final int page;
  final bool hasMore;
  final int unreadCount;

  factory NotificationPage.fromJson(Map<String, dynamic> json) =>
      NotificationPage(
        notifications: (json['notifications'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  NotificationItem.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList(),
        page: (json['page'] as num?)?.toInt() ?? 1,
        hasMore: json['hasMore'] == true,
        unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      );
}

class UnreadCount {
  const UnreadCount({required this.count});

  final int count;

  factory UnreadCount.fromJson(Map<String, dynamic> json) => UnreadCount(
    count:
        (json['unreadCount'] as num?)?.toInt() ??
        (json['count'] as num?)?.toInt() ??
        0,
  );
}
