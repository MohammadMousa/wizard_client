/// One notice for the customer (GET /api/notifications).
class AppNotice {
  final int id;
  final String type;
  final Map<String, dynamic> title;
  final Map<String, dynamic> body;
  final String? orderId;
  final DateTime? createdAt;
  final DateTime? readAt;

  const AppNotice({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.orderId,
    this.createdAt,
    this.readAt,
  });

  bool get unread => readAt == null;

  AppNotice asRead() => AppNotice(
      id: id,
      type: type,
      title: title,
      body: body,
      orderId: orderId,
      createdAt: createdAt,
      readAt: readAt ?? DateTime.now());

  factory AppNotice.fromJson(Map<String, dynamic> json) => AppNotice(
        id: (json['id'] as num).toInt(),
        type: json['type'] as String? ?? '',
        title: Map<String, dynamic>.from(json['title'] as Map? ?? const {}),
        body: Map<String, dynamic>.from(json['body'] as Map? ?? const {}),
        orderId: json['orderId'] as String?,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
        readAt: DateTime.tryParse(json['readAt'] as String? ?? ''),
      );
}
