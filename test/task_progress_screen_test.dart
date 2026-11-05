import 'package:drone_academy/models/task_model.dart';
import 'package:drone_academy/models/task_progress_model.dart';
import 'package:drone_academy/screens/task_progress_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/firebase_fakes.dart';

class ProgressScreenApi extends ApiService {
  ProgressScreenApi()
    : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  @override
  Future<List<dynamic>> fetchTaskProgressUpdates(String progressId) async => [
    {
      'id': 'history',
      'value': 0,
      'percent': 0,
      'createdAt': '2026-11-04T00:00:00Z',
      'note': 'Test history',
    },
  ];
}

void main() {
  for (final type in ['boolean', 'checklist']) {
    testWidgets(
      '$type progress controls and history render with a visible Material surface',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: TaskProgressScreen(
              apiService: ProgressScreenApi(),
              task: TaskModel(
                id: 't',
                title: 'Test task',
                type: type,
                photoRequirement: 'off',
                checklistItems: [
                  TaskChecklistItem(id: 'step', text: 'Test step'),
                ],
              ),
              progress: TaskProgressModel(
                id: 'p',
                taskId: 't',
                userId: 'u',
                type: type,
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        final control = type == 'boolean'
            ? find.byType(SwitchListTile)
            : find.byType(CheckboxListTile);
        await tester.ensureVisible(control);
        await tester.tap(control);
        await tester.pump();
        expect(find.text('100%'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
