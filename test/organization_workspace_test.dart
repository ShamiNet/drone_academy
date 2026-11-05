import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/models/organization_tree.dart';
import 'package:drone_academy/services/organization_repository.dart';
import 'package:drone_academy/screens/organization_workspace_screen.dart';
import 'package:drone_academy/widgets/organization_move_dialog.dart';

class WorkspaceRepository extends OrganizationRepository {
  bool fail = false;
  int moves = 0;
  Completer<void>? pending;
  String? destination;
  @override
  Future<OrganizationSnapshot> load() async {
    if (fail) throw StateError('offline');
    return OrganizationSnapshot(
      units: [
        {'id': 'a', 'name': 'Headquarters'},
        {'id': 'b', 'name': 'إدارة التدريب', 'parentId': 'a'},
        {'id': 'd', 'name': 'Delta'},
      ],
      people: [
        {'id': 'owner', 'displayName': 'Owner', 'role': 'owner'},
        {
          'id': 'p',
          'displayName': 'Person',
          'role': 'trainee',
          'parentId': 'owner',
        },
        {'id': 'orphan', 'displayName': 'Orphan', 'parentId': 'missing'},
      ],
    );
  }

  @override
  Future<void> move({
    required bool people,
    required String id,
    required String parentId,
    required String expectedParentId,
  }) async {
    moves++;
    if (pending != null) await pending!.future;
    destination = parentId;
  }
}

Future<void> mount(
  WidgetTester tester,
  WorkspaceRepository repo, {
  bool people = false,
  double scale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: OrganizationWorkspaceScreen(
        repository: repo,
        initialPeople: people,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Arabic search shows matching descendant with ancestor context', (
    tester,
  ) async {
    final repo = WorkspaceRepository();
    await mount(tester, repo);
    expect(find.byKey(const Key('organization-entry-b')), findsNothing);
    await tester.enterText(
      find.byKey(const Key('organization-search')),
      'اداره',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('organization-entry-b')), findsOneWidget);
    expect(find.byKey(const Key('organization-search')), findsOneWidget);
    expect(find.byKey(const Key('organization-entry-d')), findsNothing);
    expect(repo.moves, 0);
  });
  testWidgets(
    'branch focus and diagnostics inspect data without automatic repairs',
    (tester) async {
      final repo = WorkspaceRepository();
      await mount(tester, repo, people: true);
      await tester.tap(find.text('ملاحظات'));
      await tester.pumpAndSettle();
      expect(find.textContaining('غير موجود'), findsOneWidget);
      expect(repo.moves, 0);
      await tester.tap(find.text('Orphan').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('فرع: Orphan'), findsOneWidget);
      expect(repo.moves, 0);
    },
  );
  testWidgets(
    'moving requires a valid destination and preview before any mutation',
    (tester) async {
      final repo = WorkspaceRepository();
      final data = await repo.load();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showOrganizationMove(
                context,
                tree: data.units,
                entry: data.units.entries['a']!,
                repository: repo,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('إدارة التدريب'), findsNothing);
      await tester.tap(find.text('Delta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('org-confirm-move')));
      await tester.pumpAndSettle();
      expect(find.text('معاينة النقل'), findsOneWidget);
      expect(repo.moves, 0);
      await tester.tap(find.byKey(const Key('org-confirm-move')));
      await tester.pumpAndSettle();
      expect(repo.moves, 1);
      expect(repo.destination, 'd');
    },
  );
  testWidgets(
    'compact workspace remains scrollable with large text and keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(960, 1800);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = WorkspaceRepository();
      await mount(tester, repo, scale: 1.4);
      await tester.showKeyboard(find.byKey(const Key('organization-search')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 750);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'load error is retryable instead of displaying an empty hierarchy',
    (tester) async {
      final repo = WorkspaceRepository()..fail = true;
      await mount(tester, repo);
      expect(find.textContaining('تعذر تحميل الهيكل'), findsOneWidget);
      repo.fail = false;
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('organization-entry-a')), findsOneWidget);
    },
  );
  testWidgets('confirmation cannot submit the same pending move twice', (
    tester,
  ) async {
    final repo = WorkspaceRepository()..pending = Completer<void>();
    final data = await repo.load();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOrganizationMove(
              context,
              tree: data.units,
              entry: data.units.entries['a']!,
              repository: repo,
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delta'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('org-confirm-move')));
    await tester.pumpAndSettle();
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('org-confirm-move')),
    );
    button.onPressed!();
    button.onPressed!();
    await tester.pump();
    expect(repo.moves, 1);
    repo.pending!.complete();
    await tester.pumpAndSettle();
    expect(repo.moves, 1);
  });
}
