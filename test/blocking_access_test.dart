import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/services/device_identity.dart';
import 'support/firebase_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestFirestore db;
  late TestAuth auth;
  late ApiService api;
  final device = 'academy_android_${List.filled(64, 'a').join()}';
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = TestFirestore();
    auth = TestAuth()
      ..currentUser = TestUser('root', email: 'kloklop8@gmail.com');
    db.documents['academy_users/root'] = {
      'role': 'owner',
      'email': 'kloklop8@gmail.com',
    };
    db.documents['academy_users/student'] = {
      'role': 'trainee',
      'isBlocked': false,
    };
    db.documents['users/student'] = {'role': 'CLIENT', 'isBlocked': false};
    api = ApiService.forTesting(
      auth: auth,
      firestore: db,
      deviceIdProvider: () async => device,
    );
    ApiService.currentUser = {
      'uid': 'root',
      'email': 'kloklop8@gmail.com',
      'role': 'owner',
    };
  });
  tearDown(() async {
    api.stopMonitoring();
    ApiService.currentUser = null;
    await db.changes.close();
  });
  test(
    'owner block/unblock is atomic, audited, and leaves shared profile unchanged',
    () async {
      await api.setUserBlocked('student', true, reason: 'QA reason');
      expect(db.documents['academy_users/student']?['isBlocked'], true);
      expect(
        db.documents.entries
            .where((e) => e.key.startsWith('academy_block_audit/'))
            .length,
        1,
      );
      await api.setUserBlocked('student', false);
      expect(db.documents['academy_users/student']?['isBlocked'], false);
      expect(db.documents['users/student'], {
        'role': 'CLIENT',
        'isBlocked': false,
      });
    },
  );
  test('failed transaction never reports or stores a partial block', () async {
    db.failCommit = true;
    await expectLater(api.setUserBlocked('student', true), throwsStateError);
    expect(db.documents['academy_users/student']?['isBlocked'], false);
    expect(
      db.documents.keys.where((k) => k.startsWith('academy_block_audit/')),
      isEmpty,
    );
  });
  test(
    'admins cannot block users or devices and owners cannot block owner accounts',
    () async {
      auth.currentUser = TestUser('admin');
      db.documents['academy_users/admin'] = {'role': 'admin'};
      await expectLater(api.setUserBlocked('student', true), throwsStateError);
      await expectLater(api.setDeviceBlocked(device, true), throwsStateError);
      auth.currentUser = TestUser('root', email: 'kloklop8@gmail.com');
      await expectLater(api.setUserBlocked('root', true), throwsStateError);
      db.documents['academy_users/owner2'] = {'role': 'owner'};
      await expectLater(api.setUserBlocked('owner2', true), throwsStateError);
    },
  );
  test(
    'device blocks reject build IDs and never overwrite unrelated block records',
    () async {
      db.documents['blocked_devices/old-build'] = {'reason': 'legacy'};
      await expectLater(
        api.setDeviceBlocked('old-build', true),
        throwsArgumentError,
      );
      await api.setDeviceBlocked(device, true, reason: 'QA device');
      expect(
        db.documents['blocked_devices/$device']?['scope'],
        'drone-academy',
      );
      await api.setDeviceBlocked(device, false);
      expect(db.documents.containsKey('blocked_devices/$device'), false);
      expect(db.documents['blocked_devices/old-build'], {'reason': 'legacy'});
    },
  );
  test(
    'device ban blocks auto login, while fixed native owner remains unrestricted',
    () async {
      db.documents['blocked_devices/$device'] = {'reason': 'QA ban'};
      auth.currentUser = TestUser('student');
      expect(await api.tryAutoLogin(), false);
      expect(auth.currentUser, isNull);
      auth.currentUser = TestUser('root', email: 'kloklop8@gmail.com');
      db.documents['academy_users/root']!['isBlocked'] = true;
      expect(await api.tryAutoLogin(), true);
    },
  );
  test(
    'account block revokes a live session immediately without polling',
    () async {
      auth.currentUser = TestUser('student');
      ApiService.currentUser = {'uid': 'student', 'role': 'trainee'};
      final revoked = Completer<String>();
      api.startSessionProtection(onRevoked: revoked.complete);
      await db.doc('academy_users/student').update({'isBlocked': true});
      expect(
        await revoked.future.timeout(const Duration(seconds: 2)),
        isNotEmpty,
      );
      expect(auth.currentUser, isNull);
      expect(ApiService.currentUser, isNull);
    },
  );
  test(
    'device block revokes a live session and cancellation protects subsequent sessions',
    () async {
      auth.currentUser = TestUser('student');
      ApiService.currentUser = {'uid': 'student', 'role': 'trainee'};
      final revoked = Completer<String>();
      api.startSessionProtection(onRevoked: revoked.complete);
      await db.doc('blocked_devices/$device').set({'reason': 'QA ban'});
      await revoked.future.timeout(const Duration(seconds: 2));
      expect(auth.currentUser, isNull);
      auth.currentUser = TestUser('root', email: 'kloklop8@gmail.com');
      ApiService.currentUser = {'uid': 'root'};
      api.startSessionProtection(
        onRevoked: (_) => fail('Root must not be revoked'),
      );
      await db.doc('academy_users/root').update({'isBlocked': true});
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(auth.currentUser?.uid, 'root');
    },
  );
  test(
    'resume revalidates server account state and refuses unknown device identity',
    () async {
      auth.currentUser = TestUser('student');
      ApiService.currentUser = {'uid': 'student'};
      final revoked = Completer<String>();
      api.startSessionProtection(onRevoked: revoked.complete);
      db.documents['academy_users/student']!['isBlocked'] = true;
      await api.revalidateSessionAccess();
      await revoked.future;
      expect(auth.currentUser, isNull);
      auth.currentUser = TestUser('student');
      db.documents['academy_users/student']!['isBlocked'] = false;
      final unknown = ApiService.forTesting(
        auth: auth,
        firestore: db,
        deviceIdProvider: () async => null,
      );
      await expectLater(
        unknown.tryAutoLogin(),
        throwsA(isA<SessionRestoreUnavailable>()),
      );
      expect(auth.currentUser?.uid, 'student');
    },
  );
  test(
    'device identity accepts scoped hashes and rejects build identifiers',
    () {
      expect(DeviceIdentity.isScoped(device), true);
      expect(DeviceIdentity.isScoped('UP1A.123'), false);
      expect(DeviceIdentity.isScoped(null), false);
    },
  );
}
