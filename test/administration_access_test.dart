import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/utils/admin_access.dart';
import 'package:drone_academy/utils/administration_catalog.dart';
import 'package:drone_academy/widgets/administration_hub.dart';
import 'package:drone_academy/services/api_service.dart';
import 'support/firebase_fakes.dart';

class RecoveryFirestore extends TestFirestore {
  @override
  void write(String path, Json data, SetOptions? options) => super.write(path, {
    ...data,
    if (data['createdAt'] is FieldValue)
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 11, 4)),
  }, options);
}

void main() {
  test(
    'native fixed owner can recover a missing profile and blocked profile does not revoke the fixed owner',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = RecoveryFirestore();
      final identity = TestUser('root', email: 'kloklop8@gmail.com');
      final auth = TestAuth()..currentUser = identity;
      final api = ApiService.forTesting(auth: auth, firestore: db);
      expect(await api.tryAutoLogin(), true);
      expect(db.documents['academy_users/root']?['role'], 'owner');
      db.documents['academy_users/root']!['isBlocked'] = true;
      db.documents['academy_users/root']!['role'] = 'trainee';
      expect(await api.tryAutoLogin(), true);
      expect(AdminAccess.isOwner(ApiService.currentUser), true);
      ApiService.currentUser = null;
      await db.changes.close();
    },
  );
  test(
    'owner retains every assignable role while admin cannot grant administration',
    () {
      expect(
        AdminAccess.assignableRoles({'role': 'owner'}),
        containsAll(['owner', 'admin', 'trainer', 'trainee']),
      );
      expect(
        AdminAccess.assignableRoles({
          'role': 'trainee',
          'email': 'kloklop8@gmail.com',
        }),
        contains('owner'),
      );
      expect(AdminAccess.assignableRoles({'role': 'admin'}), [
        'trainee',
        'trainer',
      ]);
      expect(AdminAccess.assignableRoles({'role': 'trainer'}), isEmpty);
      expect(AdminAccess.assignableRoles({'role': 'ADMIN'}), isEmpty);
      expect(
        AdminAccess.canManageAccount({'role': 'admin'}, {'role': 'owner'}),
        false,
      );
      expect(
        AdminAccess.canManageAccount({'role': 'admin'}, {'role': 'admin'}),
        false,
      );
      expect(
        AdminAccess.canManageAccount(
          {'role': 'admin'},
          {'role': 'trainee', 'email': 'kloklop8@gmail.com'},
        ),
        false,
      );
      expect(
        AdminAccess.canManageAccount({'role': 'admin'}, {'role': 'trainee'}),
        true,
      );
    },
  );
  test(
    'every owner tool has a protected route and admin catalog contains no owner-only routes',
    () {
      for (final tool in AdministrationCatalog.owner.expand((g) => g.tools)) {
        expect(
          AdminAccess.ownerRoutes.contains(tool.route) ||
              tool.route == '/data_operations',
          true,
          reason: tool.route,
        );
      }
      for (final tool in AdministrationCatalog.admin.expand((g) => g.tools)) {
        expect(
          AdminAccess.ownerRoutes.contains(tool.route),
          false,
          reason: tool.route,
        );
        expect(
          AdminAccess.adminRoutes.contains(tool.route),
          true,
          reason: tool.route,
        );
      }
    },
  );
  test(
    'public signup rejects privileged roles before creating a native Auth account',
    () async {
      final db = TestFirestore();
      final auth = TestAuth();
      final api = ApiService.forTesting(auth: auth, firestore: db);
      for (final role in ['trainer', 'admin', 'owner', 'root']) {
        final result = await api.signup(
          email: 'qa@example.com',
          password: 'password123',
          displayName: 'QA',
          role: role,
          affiliation: 'first',
        );
        expect(result['success'], false);
      }
      expect(auth.currentUser, isNull);
      expect(db.documents, isEmpty);
      await db.changes.close();
    },
  );
  for (final owner in [true, false]) {
    testWidgets(
      'search filters ${owner ? 'owner' : 'admin'} tools and navigation resolves selected route',
      (tester) async {
        String? opened;
        await tester.pumpWidget(
          MaterialApp(
            home: AdministrationHub(owner: owner),
            onGenerateRoute: (settings) {
              opened = settings.name;
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('opened')),
              );
            },
          ),
        );
        await tester.enterText(
          find.byKey(const ValueKey('administration-search')),
          owner ? 'الصلاحيات الجماعية' : 'الواجبات والمهام',
        );
        await tester.pumpAndSettle();
        final route = owner ? '/advanced_permissions' : '/manage_tasks';
        final card = find.byKey(ValueKey(route));
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(opened, route);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'hub supports narrow phone width and large Arabic text ${owner ? 'owner' : 'admin'}',
      (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.7)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
            ),
            home: AdministrationHub(owner: owner),
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -900));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
