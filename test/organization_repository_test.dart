import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/services/organization_repository.dart';
import 'support/firebase_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestFirestore db;
  late TestAuth auth;
  late OrganizationRepository repository;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = TestFirestore();
    auth = TestAuth()
      ..currentUser = TestUser('owner', email: 'kloklop8@gmail.com');
    db.documents.addAll({
      'academy_users/owner': {'role': 'owner'},
      'org_nodes/a': {'name': 'A'},
      'org_nodes/b': {'name': 'B', 'parentId': 'a'},
      'org_nodes/c': {'name': 'C', 'parentId': 'b'},
      'academy_users/leader': {'role': 'trainer'},
      'academy_users/member': {
        'role': 'trainee',
        'parentId': '',
        'permissions': {'canViewTrainings': true},
      },
      'users/member': {'role': 'CLIENT'},
    });
    repository = OrganizationRepository(firestore: db, auth: auth);
  });
  tearDown(() async => db.changes.close());
  test(
    'move preserves authority and shared app data and creates audit evidence',
    () async {
      await repository.move(
        people: true,
        id: 'member',
        parentId: 'leader',
        expectedParentId: '',
      );
      expect(db.documents['academy_users/member']?['parentId'], 'leader');
      expect(db.documents['academy_users/member']?['role'], 'trainee');
      expect(db.documents['academy_users/member']?['permissions'], {
        'canViewTrainings': true,
      });
      expect(db.documents['users/member'], {'role': 'CLIENT'});
      expect(
        db.documents.keys
            .where((k) => k.startsWith('academy_org_audit/'))
            .length,
        1,
      );
    },
  );
  test('self and descendant moves are rejected atomically', () async {
    for (final parent in ['a', 'c']) {
      await expectLater(
        repository.move(
          people: false,
          id: 'a',
          parentId: parent,
          expectedParentId: '',
        ),
        throwsStateError,
      );
    }
    expect(db.documents['org_nodes/a']?['parentId'], isNull);
    expect(
      db.documents.keys.where((k) => k.startsWith('academy_org_audit/')),
      isEmpty,
    );
  });
  test(
    'stale preview and missing destinations cannot overwrite current relationships',
    () async {
      await expectLater(
        repository.move(
          people: false,
          id: 'b',
          parentId: '',
          expectedParentId: 'other',
        ),
        throwsStateError,
      );
      await expectLater(
        repository.move(
          people: false,
          id: 'b',
          parentId: 'missing',
          expectedParentId: 'a',
        ),
        throwsStateError,
      );
      expect(db.documents['org_nodes/b']?['parentId'], 'a');
    },
  );
  test(
    'owner stays root, blocked supervisors and malformed document paths are refused',
    () async {
      await expectLater(
        repository.move(
          people: true,
          id: 'owner',
          parentId: 'leader',
          expectedParentId: '',
        ),
        throwsStateError,
      );
      db.documents['academy_users/leader']!['isBlocked'] = true;
      await expectLater(
        repository.move(
          people: true,
          id: 'member',
          parentId: 'leader',
          expectedParentId: '',
        ),
        throwsStateError,
      );
      await expectLater(
        repository.move(
          people: true,
          id: 'member',
          parentId: 'path/nested/value',
          expectedParentId: '',
        ),
        throwsArgumentError,
      );
    },
  );
  test(
    'fresh authorization rejects admin and failure leaves no partial changes',
    () async {
      auth.currentUser = TestUser('admin');
      db.documents['academy_users/admin'] = {'role': 'admin'};
      await expectLater(
        repository.move(
          people: false,
          id: 'b',
          parentId: '',
          expectedParentId: 'a',
        ),
        throwsStateError,
      );
      auth.currentUser = TestUser('owner', email: 'kloklop8@gmail.com');
      db.failCommit = true;
      await expectLater(
        repository.move(
          people: false,
          id: 'b',
          parentId: '',
          expectedParentId: 'a',
        ),
        throwsStateError,
      );
      expect(db.documents['org_nodes/b']?['parentId'], 'a');
    },
  );
  test(
    'unit edits preserve color and parent while new units require valid parents',
    () async {
      db.documents['org_nodes/b']!['nodeColor'] = 0xFF123456;
      await repository.saveUnit(
        id: 'b',
        name: 'Updated',
        responsibility: 'Training',
        notes: 'Notes',
      );
      expect(db.documents['org_nodes/b']?['parentId'], 'a');
      expect(db.documents['org_nodes/b']?['nodeColor'], 0xFF123456);
      await expectLater(
        repository.saveUnit(
          name: 'New',
          responsibility: '',
          notes: '',
          parentId: 'missing',
        ),
        throwsStateError,
      );
    },
  );
  test(
    'data load distinguishes connection failure from empty structure',
    () async {
      final data = await repository.load();
      expect(data.units.entries.length, 3);
      expect(data.people.entries.containsKey('member'), true);
      db.error = StateError('offline');
      await expectLater(repository.load(), throwsStateError);
    },
  );
}
