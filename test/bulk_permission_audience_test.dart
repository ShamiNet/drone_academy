import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/models/permission_audience.dart';
import 'package:drone_academy/screens/advanced_permissions_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'support/firebase_fakes.dart';

class PreviewApi extends ApiService {
  PreviewApi() : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  Map<String, dynamic>? submitted;
  @override
  Future<List<Map<String, dynamic>>> previewPermissionAudience() async => [
    {
      'uid': 'student',
      'displayName': 'حساب المعاينة',
      'role': 'trainee',
      'unitType': 'liwa',
      'affiliation': 'third',
    },
  ];
  @override
  Future<Map<String, dynamic>> updateBulkPermissions({
    required String targetType,
    String? targetValue,
    required bool includeAdmins,
    required Map<String, bool> permissions,
    List<String>? expectedUserIds,
  }) async {
    submitted = {
      'scope': targetValue,
      'permissions': permissions,
      'ids': expectedUserIds,
    };
    return {'updatedCount': 1};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('central companies never match brigades with the same affiliation', () {
    final central = {'unitType': 'markazia', 'affiliation': 'third'};
    expect(PermissionAudience.matches(central, 'liwa:third'), false);
    expect(PermissionAudience.matches(central, 'markazia'), true);
    expect(PermissionAudience.matches(central, 'markazia:third'), true);
    expect(
      PermissionAudience.matches({
        ...central,
        'division': 'المركزية',
      }, 'markazia:third'),
      true,
    );
    expect(
      PermissionAudience.matches({
        'division': 'اللواء الثالث',
        'role': 'trainee',
      }, 'liwa:third'),
      true,
    );
    expect(
      PermissionAudience.matches({'affiliation': 'central'}, 'markazia'),
      true,
    );
    expect(
      PermissionAudience.matches({'affiliation': 'third'}, 'liwa:third'),
      true,
    );
    expect(PermissionAudience.matches({}, 'unknown'), true);
  });
  test(
    'partial changes preserve both legacy and mapped unrelated permissions',
    () {
      expect(
        PermissionAudience.merge(
          {'canViewTasks': true},
          {'canViewQuizzes': true},
        ),
        {'canViewTasks': true, 'canViewQuizzes': true},
      );
      expect(
        PermissionAudience.merge(
          {
            'permissions': {'canViewTasks': true, 'customFlag': true},
            'canViewQuizzes': true,
          },
          {'canViewQuizzes': false},
        ),
        {'canViewTasks': true, 'customFlag': true, 'canViewQuizzes': false},
      );
    },
  );
  test(
    'transaction updates only confirmed accounts in the current unit and protects owners and shared data',
    () async {
      SharedPreferences.setMockInitialValues({});
      final db = TestFirestore();
      final auth = TestAuth()
        ..currentUser = TestUser('root', email: 'kloklop8@gmail.com');
      db.documents.addAll({
        'academy_users/root': {'role': 'owner'},
        'academy_users/one': {
          'role': 'trainee',
          'unitType': 'liwa',
          'affiliation': 'third',
          'canViewTasks': true,
        },
        'academy_users/central': {
          'role': 'trainee',
          'unitType': 'markazia',
          'affiliation': 'third',
        },
        'academy_users/other': {'role': 'trainee', 'affiliation': 'first'},
        'academy_users/new': {'role': 'trainee', 'affiliation': 'third'},
        'academy_users/owner': {'role': 'owner', 'affiliation': 'third'},
        'users/one': {'role': 'CLIENT', 'canViewTasks': true},
      });
      final api = ApiService.forTesting(auth: auth, firestore: db);
      final result = await api.updateBulkPermissions(
        targetType: 'unit',
        targetValue: 'liwa:third',
        includeAdmins: true,
        permissions: {'canViewQuizzes': true},
        expectedUserIds: ['one', 'central', 'other', 'root', 'owner'],
      );
      expect(result['updatedCount'], 1);
      expect(db.documents['academy_users/one']!['permissions'], {
        'canViewTasks': true,
        'canViewQuizzes': true,
      });
      for (final id in ['central', 'other', 'new', 'root', 'owner']) {
        expect(db.documents['academy_users/$id']!['permissions'], isNull);
      }
      expect(db.documents['users/one'], {
        'role': 'CLIENT',
        'canViewTasks': true,
      });
      final again = await api.updateBulkPermissions(
        targetType: 'unit',
        targetValue: 'liwa:third',
        includeAdmins: true,
        permissions: {'canViewQuizzes': true},
        expectedUserIds: ['one'],
      );
      expect(again['updatedCount'], 0);
      await expectLater(
        api.updateBulkPermissions(
          targetType: 'unit',
          targetValue: 'liwa:third',
          includeAdmins: false,
          permissions: {'canInventPermission': true},
        ),
        throwsArgumentError,
      );
      auth.currentUser = TestUser('admin');
      db.documents['academy_users/admin'] = {'role': 'admin'};
      await expectLater(api.previewPermissionAudience(), throwsStateError);
      await expectLater(
        api.updateBulkPermissions(
          targetType: 'all',
          includeAdmins: true,
          permissions: {'canViewTasks': true},
        ),
        throwsStateError,
      );
      await db.changes.close();
    },
  );
  testWidgets(
    'preview requires confirmation and sends one permission with confirmed IDs',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = PreviewApi();
      await tester.pumpWidget(
        MaterialApp(home: AdvancedPermissionsScreen(apiService: api)),
      );
      await tester.pumpAndSettle();
      expect(find.text('حساب المعاينة'), findsOneWidget);
      expect(api.submitted, isNull);
      await tester.ensureVisible(find.text('تفعيل الصلاحية لـ 1 حساب'));
      await tester.tap(find.text('تفعيل الصلاحية لـ 1 حساب'));
      await tester.pumpAndSettle();
      expect(find.text('تأكيد تفعيل الصلاحية'), findsOneWidget);
      expect(api.submitted, isNull);
      await tester.tap(find.text('تأكيد التطبيق'));
      await tester.pumpAndSettle();
      expect(api.submitted, {
        'scope': 'liwa:third',
        'permissions': {'canViewTrainings': true},
        'ids': ['student'],
      });
      expect(tester.takeException(), isNull);
    },
  );
}
