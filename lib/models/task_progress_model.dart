import 'package:cloud_firestore/cloud_firestore.dart';

// lib/models/task_progress_model.dart
//
// نموذج تقدم مستخدم واحد في واجب معيّن لتكرار (occurrence) معيّن، مع سجل تحديثاته.

class TaskProgressUpdateEntry {
  final String id;
  final num value;
  final num? delta;
  final String note;
  final String photoUrl;
  final int percent;
  final DateTime? createdAt;
  final String createdByUid;

  TaskProgressUpdateEntry({
    required this.id,
    this.value = 0,
    this.delta,
    this.note = '',
    this.photoUrl = '',
    this.percent = 0,
    this.createdAt,
    this.createdByUid = '',
  });

  factory TaskProgressUpdateEntry.fromMap(Map<String, dynamic> map) {
    return TaskProgressUpdateEntry(
      id: (map['id'] ?? '').toString(),
      value: map['value'] is num
          ? map['value'] as num
          : num.tryParse(map['value']?.toString() ?? '') ?? 0,
      delta: map['delta'] == null
          ? null
          : (map['delta'] is num
                ? map['delta'] as num
                : num.tryParse(map['delta'].toString())),
      note: map['note']?.toString() ?? '',
      photoUrl: map['photoUrl']?.toString() ?? '',
      percent: int.tryParse(map['percent']?.toString() ?? '') ?? 0,
      createdAt: map['createdAt'] == null
          ? null
          : map['createdAt'] is Timestamp
          ? (map['createdAt'] as Timestamp).toDate()
          : DateTime.tryParse(map['createdAt'].toString()),
      createdByUid: map['createdByUid']?.toString() ?? '',
    );
  }
}

class TaskProgressModel {
  final String id;
  final String taskId;
  final String taskTitle;
  final String userId;
  final String userName;
  final String userRole;
  final String occurrenceKey;
  final String type; // counter | checklist | boolean
  final int targetValue;
  final String unit;
  final int currentValue;
  final List<String> checkedItemIds;
  final bool isDone;
  final int percent;
  final String status; // pending | in_progress | completed | overdue
  final DateTime? deadlineAt;
  final DateTime? lastUpdateAt;
  final DateTime? completedAt;

  TaskProgressModel({
    required this.id,
    required this.taskId,
    this.taskTitle = '',
    required this.userId,
    this.userName = '',
    this.userRole = '',
    this.occurrenceKey = 'once',
    this.type = 'counter',
    this.targetValue = 0,
    this.unit = '',
    this.currentValue = 0,
    this.checkedItemIds = const [],
    this.isDone = false,
    this.percent = 0,
    this.status = 'pending',
    this.deadlineAt,
    this.lastUpdateAt,
    this.completedAt,
  });

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }

  factory TaskProgressModel.fromMap(Map<String, dynamic> map) {
    return TaskProgressModel(
      id: (map['id'] ?? '').toString(),
      taskId: map['taskId']?.toString() ?? '',
      taskTitle: map['taskTitle']?.toString() ?? '',
      userId: map['userId']?.toString() ?? '',
      userName: map['userName']?.toString() ?? '',
      userRole: map['userRole']?.toString() ?? '',
      occurrenceKey: map['occurrenceKey']?.toString() ?? 'once',
      type: map['type']?.toString() ?? 'counter',
      targetValue: int.tryParse(map['targetValue']?.toString() ?? '') ?? 0,
      unit: map['unit']?.toString() ?? '',
      currentValue: int.tryParse(map['currentValue']?.toString() ?? '') ?? 0,
      checkedItemIds: (map['checkedItemIds'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      isDone: map['isDone'] == true,
      percent: int.tryParse(map['percent']?.toString() ?? '') ?? 0,
      status: map['status']?.toString() ?? 'pending',
      deadlineAt: _parseDate(map['deadlineAt']),
      lastUpdateAt: _parseDate(map['lastUpdateAt']),
      completedAt: _parseDate(map['completedAt']),
    );
  }

  bool get isOverdue => status == 'overdue';
  bool get isCompleted => status == 'completed';
  bool get isPending => status == 'pending';
  bool get isInProgress => status == 'in_progress';

  String get progressLabel {
    if (type == 'counter') {
      return '$currentValue / $targetValue ${unit.isNotEmpty ? unit : ''}'
          .trim();
    }
    if (type == 'checklist') {
      return '${checkedItemIds.length} عنصر منجز';
    }
    return isDone ? 'تم الإنجاز' : 'لم يُنجز بعد';
  }

  String get statusLabel {
    switch (status) {
      case 'completed':
        return 'منجز';
      case 'overdue':
        return 'متأخر';
      case 'in_progress':
        return 'قيد التنفيذ';
      default:
        return 'لم يبدأ';
    }
  }
}
