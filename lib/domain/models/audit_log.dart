class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.timestamp,
    required this.actorName,
    required this.actorRole,
    required this.action,
    required this.details,
    required this.success,
  });

  final String id;
  final String timestamp;
  final String actorName;
  final String actorRole;
  final String action;
  final String details;
  final bool success;

  Map<String, dynamic> toMap() => {
        'id': id,
        'timestamp': timestamp,
        'actorName': actorName,
        'actorRole': actorRole,
        'action': action,
        'details': details,
        'success': success ? 1 : 0,
      };

  factory AuditLogEntry.fromMap(Map<String, dynamic> map) {
    return AuditLogEntry(
      id: map['id']?.toString() ?? '',
      timestamp: map['timestamp']?.toString() ?? '',
      actorName: map['actorName']?.toString() ?? '',
      actorRole: map['actorRole']?.toString() ?? '',
      action: map['action']?.toString() ?? '',
      details: map['details']?.toString() ?? '',
      success: map['success'] == 1 || map['success'] == true,
    );
  }
}
