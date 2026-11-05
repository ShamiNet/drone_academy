import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/models/app_backup.dart';
import 'package:drone_academy/services/backup_service.dart';
import 'package:drone_academy/services/backup_file_service.dart';
import 'package:drone_academy/screens/data_operations_screen.dart';
import 'package:drone_academy/widgets/admin_route_guard.dart';
import 'support/firebase_fakes.dart';

class MemoryFiles extends BackupFileService {
  List<int>? bytes;
  String? destination;
  int saves = 0;
  @override
  Future<List<int>?> pick() async => bytes;
  @override
  Future<String?> save(
    AppBackup backup, {
    String prefix = 'drone_backup',
  }) async {
    saves++;
    return destination;
  }
}

void main() {
  testWidgets('denied route never constructs a privileged screen', (
    tester,
  ) async {
    var built = false;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminRouteGuard(
          verifier: () async => {'role': 'trainee'},
          builder: (_) {
            built = true;
            return const Text('secret');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(built, false);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
  });
  testWidgets('admin cannot construct owner route and designated owner can', (
    tester,
  ) async {
    var built = 0;
    Widget guard(Map<String, dynamic> actor) => MaterialApp(
      home: AdminRouteGuard(
        key: UniqueKey(),
        ownerOnly: true,
        verifier: () async => actor,
        builder: (_) {
          built++;
          return const Scaffold(body: Text('owner'));
        },
      ),
    );
    await tester.pumpWidget(guard({'role': 'admin'}));
    await tester.pumpAndSettle();
    expect(built, 0);
    await tester.pumpWidget(
      guard({'role': 'trainee', 'email': 'kloklop8@gmail.com'}),
    );
    await tester.pumpAndSettle();
    expect(built, 1);
  });
  testWidgets('restore requires preview and saved safety copy before writing', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(480, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = TestFirestore();
    addTearDown(db.changes.close);
    final files = MemoryFiles()
      ..bytes = AppBackup(
        projectId: 'qa',
        sections: {
          'notes': [
            BackupRecord('daily_notes/new', {'text': 'restored'}),
          ],
        },
      ).toBytes();
    final service = BackupService.forTesting(
      firestore: db,
      authorize: () async => {'uid': 'owner', 'role': 'owner'},
      projectId: 'qa',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DataOperationsScreen(service: service, files: files),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('استعادة ملف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختيار ملف JSON'));
    await tester.pumpAndSettle();
    expect(db.documents, isEmpty);
    final preview = find.text('معاينة الاستعادة دون كتابة');
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(db.documents, isEmpty);
    final execute = find.text('تنفيذ خطة الاستعادة');
    await tester.ensureVisible(execute);
    await tester.tap(execute);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(db.documents, isEmpty);
    expect(files.saves, 0);
    await tester.tap(execute);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ النسخة السابقة والمتابعة'));
    await tester.pumpAndSettle();
    expect(files.saves, 1);
    expect(db.documents, isEmpty);
    files.destination = 'memory://safety.json';
    await tester.ensureVisible(execute);
    await tester.tap(execute);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ النسخة السابقة والمتابعة'));
    await tester.pumpAndSettle();
    expect(db.documents['daily_notes/new']?['text'], 'restored');
    expect(tester.takeException(), isNull);
  });
  testWidgets('cancelled export does not report a saved backup', (
    tester,
  ) async {
    final db = TestFirestore();
    addTearDown(db.changes.close);
    final files = MemoryFiles();
    await tester.pumpWidget(
      MaterialApp(
        home: DataOperationsScreen(
          service: BackupService.forTesting(
            firestore: db,
            authorize: () async => {'uid': 'a', 'role': 'admin'},
            projectId: 'qa',
          ),
          files: files,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('تصدير 1 أقسام');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('أُلغي الحفظ؛ لم يُصدَّر ملف.'), findsOneWidget);
    expect(db.documents, isEmpty);
  });
}
