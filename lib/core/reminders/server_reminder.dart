/// Where a shopping item went back to and why, as the server recorded it
/// when it wrote the notice.
class MoveNotice {
  const MoveNotice({
    required this.item,
    required this.backList,
    required this.targetList,
    required this.waited,
  });

  final String item;
  final String backList;
  final String targetList;

  /// `true`: the target list was not synced for over a week. `false`: the
  /// server did not accept the item there.
  final bool waited;
}

/// A reminder as `/reminders/upcoming` and `/reminders/pending` list it.
class ServerReminder {
  const ServerReminder({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.firesAt,
    this.title = '',
    this.partnerCycle = false,
    this.cycleOwnerName,
    this.preventionSubjectName,
    this.moveNotice,
  });

  final int id;

  /// `entity_type`: what kind of thing the reminder is about.
  final String entityType;
  final int entityId;

  /// The moment the reminder is due.
  final DateTime firesAt;

  /// What the server calls the thing. For the cycle kinds this is a day
  /// (`YYYY-MM-DD`), not a name.
  final String title;

  /// A cycle reminder handed on to a partner rather than the person's own.
  final bool partnerCycle;
  final String? cycleOwnerName;

  /// Set when a prevention reminder is about a person in the account's care.
  final String? preventionSubjectName;
  final MoveNotice? moveNotice;

  /// Returns `null` for a row that cannot be planned: without an id, a kind
  /// or a readable time.
  static ServerReminder? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final entityType = json['entity_type'];
    final firesAt = _instant(json['fires_at']) ?? _instant(json['remind_at']);
    if (id is! int || entityType is! String || firesAt == null) return null;

    final notice = json['move_notice'];
    final title = json['entity_title'];
    final owner = json['cycle_owner_name'];
    final subject = json['prevention_subject_name'];
    final entityId = json['entity_id'];
    return ServerReminder(
      id: id,
      entityType: entityType,
      entityId: entityId is int ? entityId : 0,
      firesAt: firesAt,
      title: title is String ? title : '',
      partnerCycle: json['cycle_anchor_kind'] == 'partner_period',
      cycleOwnerName: owner is String && owner.isNotEmpty ? owner : null,
      // Only the row inherited from the person in care names that person.
      preventionSubjectName:
          json['assigned_from'] != null &&
              subject is String &&
              subject.isNotEmpty
          ? subject
          : null,
      moveNotice: notice is Map<String, dynamic>
          ? MoveNotice(
              item: '${notice['item_name'] ?? ''}',
              backList: '${notice['back_list_name'] ?? ''}',
              targetList: '${notice['target_list_name'] ?? ''}',
              waited: notice['reason'] == 'waited',
            )
          : null,
    );
  }
}

/// `fires_at` carries a `Z`. `remind_at` is the stored value: UTC without a
/// zone, with or without seconds; rows written by old servers may carry an
/// offset.
DateTime? _instant(Object? value) {
  if (value is! String || value.isEmpty) return null;
  final hasZone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(value);
  return DateTime.tryParse(hasZone ? value : '${value}Z')?.toUtc();
}

/// Reads the `data` list of one of the two routes. Rows that cannot be
/// planned are left out rather than failing the whole list.
List<ServerReminder> parseReminders(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) return const [];
  return [
    for (final row in data)
      if (row is Map<String, dynamic>) ?ServerReminder.fromJson(row),
  ];
}
