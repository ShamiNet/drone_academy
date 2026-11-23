import 'package:cloud_firestore/cloud_firestore.dart';

// lib/models/task_model.dart
//
// نموذج الواجب اليومي الذي ينشئه الأونر/الأدمن، بما في ذلك الاستهداف
// (الكل / دور محدد / مستخدمين محددين) والتكرار (مرة واحدة / أسبوعي بأيام محددة).

class TaskChecklistItem {
  final String id;
  final String text;

  TaskChecklistItem({required this.id, required this.text});

  factory TaskChecklistItem.fromMap(Map<String, dynamic> map) {
    return TaskChecklistItem(
      id: map['id']?.toString() ?? '',
      text: map['text']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toMap() => {'id': id, 'text': text};
}

class TaskModel {
  final String id;
  final String title;
  final String description;
  final String type; // counter | checklist | boolean
  final int targetValue;
  final String unit;
  final List<TaskChecklistItem> checklistItems;
  final String assignMode; // all | role | users
  final String assignRole;
  final List<String> assignUserIds;
  final String recurrence; // once | weekly
  final List<int> daysOfWeek; // 1=الإثنين .. 7=الأحد (ISO)
  final DateTime? startDate;
  final DateTime? endDate;
  final String dailyDeadlineTime; // "HH:mm"
  final String priority; // low | medium | high
  final bool reminderEnabled;
  final String photoRequirement; // off | optional | required
  final bool isActive;
  final String createdBy;
  final String createdByName;
  final DateTime? createdAt;

  TaskModel({
    required this.id,
    required this.title,
    this.description = '',
    this.type = 'counter',
    this.targetValue = 0,
    this.unit = '',
    this.checklistItems = const [],
    this.assignMode = 'all',
    this.assignRole = '',
    this.assignUserIds = const [],
    this.recurrence = 'once',
    this.daysOfWeek = const [],
    this.startDate,
    this.endDate,
    this.dailyDeadlineTime = '23:59',
    this.priority = 'medium',
    this.reminderEnabled = true,
    this.photoRequirement = 'optional',
    this.isActive = true,
    this.createdBy = '',
    this.createdByName = '',
    this.createdAt,
  });

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is num) return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    return DateTime.tryParse(value.toString())?.toLocal();
  }

  factory TaskModel.fromMap(Map<String, dynamic> map) {
    return TaskModel(
      id: (map['id'] ?? '').toString(),
      title: map['title']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      type: map['type']?.toString() ?? 'counter',
      targetValue: int.tryParse(map['targetValue']?.toString() ?? '') ?? 0,
      unit: map['unit']?.toString() ?? '',
      checklistItems: (map['checklistItems'] as List<dynamic>? ?? [])
          .map(
            (item) => TaskChecklistItem.fromMap(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      assignMode: map['assignMode']?.toString() ?? 'all',
      assignRole: map['assignRole']?.toString() ?? '',
      assignUserIds: (map['assignUserIds'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      recurrence: map['recurrence']?.toString() ?? 'once',
      daysOfWeek: (map['daysOfWeek'] as List<dynamic>? ?? [])
          .map((e) => int.tryParse(e.toString()) ?? 0)
          .where((d) => d >= 1 && d <= 7)
          .toList(),
      startDate: _parseDate(map['startAtMillis'] ?? map['startDate']),
      endDate: _parseDate(map['endDate']),
      dailyDeadlineTime: map['dailyDeadlineTime']?.toString() ?? '23:59',
      priority: map['priority']?.toString() ?? 'medium',
      reminderEnabled: map['reminderEnabled'] != false,
      photoRequirement: map['photoRequirement']?.toString() ?? 'optional',
      isActive: map['isActive'] != false,
      createdBy: map['createdBy']?.toString() ?? '',
      createdByName: map['createdByName']?.toString() ?? '',
      createdAt: _parseDate(map['createdAt']),
    );
  }

  // البيانات المُرسلة للسيرفر عند الإنشاء/التعديل
  Map<String, dynamic> toPayload() {
    return {
      'title': title,
      'description': description,
      'type': type,
      'targetValue': targetValue,
      'unit': unit,
      'checklistItems': checklistItems.map((e) => e.toMap()).toList(),
      'assignMode': assignMode,
      'assignRole': assignRole,
      'assignUserIds': assignUserIds,
      'recurrence': recurrence,
      'daysOfWeek': daysOfWeek,
      'startDate': startDate?.toIso8601String(),
      'startAtMillis': startDate?.millisecondsSinceEpoch,
      if (endDate != null) 'endDate': endDate!.toIso8601String(),
      'dailyDeadlineTime': dailyDeadlineTime,
      'priority': priority,
      'reminderEnabled': reminderEnabled,
      'photoRequirement': photoRequirement,
      'createdByName': createdByName,
    };
  }

  static const List<String> weekdayLabels = [
    '',
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  bool hasStarted(DateTime now) =>
      startDate == null || !now.isBefore(startDate!);

  bool get isCounter => type == 'counter';
  bool get isChecklist => type == 'checklist';
  bool get isBoolean => type == 'boolean';

  String get typeLabel {
    switch (type) {
      case 'checklist':
        return 'قائمة خطوات';
      case 'boolean':
        return 'إتمام بسيط';
      default:
        return 'رقمي (هدف تراكمي)';
    }
  }

  String get priorityLabel {
    switch (priority) {
      case 'high':
        return 'عالية';
      case 'low':
        return 'منخفضة';
      default:
        return 'متوسطة';
    }
  }

  String get assignmentLabel {
    switch (assignMode) {
      case 'role':
        return 'كل مستخدمي دور: $assignRole';
      case 'users':
        return '${assignUserIds.length} مستخدم محدد';
      default:
        return 'جميع المستخدمين';
    }
  }

  String get recurrenceLabel {
    if (recurrence == 'weekly') {
      final days = daysOfWeek
          .where((d) => d >= 1 && d <= 7)
          .map((d) => weekdayLabels[d])
          .join('، ');
      return days.isEmpty ? 'أسبوعي' : 'أسبوعي: $days';
    }
    return 'مرة واحدة';
  }

  String get photoRequirementLabel {
    switch (photoRequirement) {
      case 'required':
        return 'صورة إلزامية';
      case 'off':
        return 'بدون صورة';
      default:
        return 'صورة اختيارية';
    }
  }
}
