class AppNotification {
  const AppNotification({
    required this.id,
    required this.companyId,
    required this.type,
    required this.entityType,
    required this.entityId,
    required this.titleAr,
    required this.titleEn,
    required this.bodyAr,
    required this.bodyEn,
    required this.actionPath,
    required this.status,
    required this.createdAt,
    required this.readAt,
    required this.resolvedAt,
    required this.expiresAt,
    this.recipientUserId,
  });
  final String id,
      companyId,
      type,
      entityType,
      entityId,
      titleAr,
      titleEn,
      bodyAr,
      bodyEn,
      status,
      createdAt;
  final String? actionPath, readAt, resolvedAt, expiresAt, recipientUserId;
  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
    id: '${j['id'] ?? ''}',
    companyId: '${j['company_id'] ?? j['companyId'] ?? ''}',
    type: '${j['type'] ?? ''}',
    entityType: '${j['entity_type'] ?? j['entityType'] ?? ''}',
    entityId: '${j['entity_id'] ?? j['entityId'] ?? ''}',
    titleAr: '${j['title_ar'] ?? j['titleAr'] ?? ''}',
    titleEn: '${j['title_en'] ?? j['titleEn'] ?? ''}',
    bodyAr: '${j['body_ar'] ?? j['bodyAr'] ?? ''}',
    bodyEn: '${j['body_en'] ?? j['bodyEn'] ?? ''}',
    actionPath: (j['action_path'] ?? j['actionPath'])?.toString(),
    status: '${j['status'] ?? 'unread'}',
    createdAt: '${j['created_at'] ?? j['createdAt'] ?? ''}',
    readAt: j['read_at']?.toString(),
    resolvedAt: j['resolved_at']?.toString(),
    expiresAt: j['expires_at']?.toString(),
    recipientUserId:
        (j['recipient_user_id'] ?? j['recipientUserId'] ?? j['recipient_id'])
            ?.toString(),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'company_id': companyId,
    'type': type,
    'entity_type': entityType,
    'entity_id': entityId,
    'title_ar': titleAr,
    'title_en': titleEn,
    'body_ar': bodyAr,
    'body_en': bodyEn,
    'action_path': actionPath,
    'status': status,
    'created_at': createdAt,
    'read_at': readAt,
    'resolved_at': resolvedAt,
    'expires_at': expiresAt,
    'recipient_user_id': recipientUserId,
    '_company': companyId,
  };
  String title(bool ar) => ar ? titleAr : titleEn;
  String body(bool ar) => ar ? bodyAr : bodyEn;
}
