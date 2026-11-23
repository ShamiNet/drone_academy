import '../models/task_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Computes stored progress from the task definition, never from a caller's %.
Map<String, dynamic> buildTaskProgressUpdate({
  required Map<String, dynamic> task,
  required Map<String, dynamic> progress,
  required Map<String, dynamic> input,
  required DateTime now,
}) {
  if (!TaskModel.fromMap(task).hasStarted(now)) {
    throw const TaskNotStarted();
  }
  final result = <String, dynamic>{
    'lastUpdateAt': FieldValue.serverTimestamp(),
    'notes': input['note'] ?? input['notes'] ?? '',
    if (input['photoUrl'] != null) 'photoUrl': input['photoUrl'],
  };
  final type = task['type'] ?? progress['type'];
  int percent;
  switch (type) {
    case 'counter':
      final value = input['absoluteValue'] ?? progress['currentValue'] ?? 0;
      final target = task['targetValue'];
      if (value is! int || value < 0 || target is! num || target <= 0) {
        throw ArgumentError('Invalid counter value or target');
      }
      result['currentValue'] = value;
      percent = value >= target
          ? 100
          : (value / target * 100).round().clamp(0, 99);
    case 'checklist':
      final validIds = (task['checklistItems'] as List? ?? [])
          .map((item) => (item as Map)['id'].toString())
          .toSet();
      final checked =
          (input['checkedItemIds'] ?? progress['checkedItemIds'] ?? []) as List;
      final selected = checked.map((id) => id.toString()).toSet();
      if (!validIds.containsAll(selected)) {
        throw ArgumentError('Unknown checklist item');
      }
      result['checkedItemIds'] = selected.toList();
      percent = validIds.isEmpty
          ? 0
          : selected.length == validIds.length
          ? 100
          : (selected.length / validIds.length * 100).round().clamp(0, 99);
    case 'boolean':
      final done = input['isDone'] ?? progress['isDone'] ?? false;
      if (done is! bool) throw ArgumentError('Invalid completion flag');
      result['isDone'] = done;
      percent = done ? 100 : 0;
    default:
      throw ArgumentError('Unsupported task type');
  }
  final rawDeadline = progress['deadlineAt'];
  final deadline = rawDeadline is Timestamp
      ? rawDeadline.toDate()
      : DateTime.tryParse(rawDeadline?.toString() ?? '');
  result['percent'] = percent;
  result['status'] = percent == 100
      ? 'completed'
      : deadline != null && deadline.isBefore(now)
      ? 'overdue'
      : percent > 0
      ? 'in_progress'
      : 'pending';
  result['completedAt'] = percent == 100
      ? (progress['completedAt'] ?? FieldValue.serverTimestamp())
      : null;
  return result;
}

class TaskNotStarted implements Exception {
  const TaskNotStarted();
}
