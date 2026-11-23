import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/models/task_model.dart';
import 'package:drone_academy/models/task_progress_model.dart';
import 'package:drone_academy/services/task_progress_update.dart';
import 'package:drone_academy/services/offline_outbox_service.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/screens/task_progress_screen.dart';
import 'support/firebase_fakes.dart';

class TaskStartApi extends ApiService {
  TaskStartApi()
    : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  @override
  Future<List<dynamic>> fetchTaskProgressUpdates(String id) async => [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('start boundary is inclusive and survives canonical serialization', () {
    final start = DateTime.utc(2026, 11, 23, 12, 30);
    final task = TaskModel(id: 't', title: 'Task', startDate: start);
    expect(
      task.hasStarted(start.subtract(const Duration(milliseconds: 1))),
      false,
    );
    expect(task.hasStarted(start), true);
    expect(task.hasStarted(start.add(const Duration(milliseconds: 1))), true);
    expect(
      TaskModel.fromMap(task.toPayload()).startDate?.millisecondsSinceEpoch,
      start.millisecondsSinceEpoch,
    );
    expect(TaskModel(id: 't', title: 'Task').hasStarted(start), true);
  });
  test(
    'future progress is not stored or queued for later synchronization',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = TestFirestore();
      db.documents['tasks/t'] = {
        'type': 'boolean',
        'assignMode': 'all',
        'startAtMillis': DateTime.now()
            .add(const Duration(days: 1))
            .millisecondsSinceEpoch,
      };
      final api = ApiService.forTesting(auth: TestAuth(), firestore: db);
      ApiService.currentUser = {'uid': 'u', 'role': 'trainee'};
      final result = await api.submitTaskProgressUpdateWithOfflineFallback({
        'progressId': 'p',
        'taskId': 't',
        'isDone': true,
      });
      expect(result, OfflineSubmitStatus.failed);
      expect(
        db.documents.keys.where((key) => key.startsWith('task_progress/')),
        isEmpty,
      );
      expect(
        await OfflineOutboxService.instance.getPendingMutations(),
        isEmpty,
      );
      ApiService.currentUser = null;
      await db.changes.close();
    },
  );
  test(
    'progress calculation rejects early updates and accepts the exact start',
    () {
      final now = DateTime.utc(2026, 11, 23, 12);
      final task = {
        'type': 'boolean',
        'startAtMillis': now.millisecondsSinceEpoch,
      };
      expect(
        () => buildTaskProgressUpdate(
          task: task,
          progress: {},
          input: {'isDone': true},
          now: now.subtract(const Duration(milliseconds: 1)),
        ),
        throwsA(isA<TaskNotStarted>()),
      );
      expect(
        buildTaskProgressUpdate(
          task: task,
          progress: {},
          input: {'isDone': true},
          now: now,
        )['percent'],
        100,
      );
    },
  );
  testWidgets(
    'directly opened future task has no interactive progress controls',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TaskProgressScreen(
            apiService: TaskStartApi(),
            task: TaskModel(
              id: 't',
              title: 'Future task',
              type: 'boolean',
              startDate: DateTime.now().add(const Duration(days: 1)),
            ),
            progress: TaskProgressModel(
              id: 'p',
              taskId: 't',
              userId: 'u',
              type: 'boolean',
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('لم يحن موعد بدء الواجب بعد'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('حفظ التقدم'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
