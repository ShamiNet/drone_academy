import 'package:flutter/material.dart';
import 'package:drone_academy/screens/auth_gate.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/services/api_service.dart';
import 'support/firebase_fakes.dart';

class DelayedUser extends TestUser {
  DelayedUser() : super('student');
  final ready = Completer<void>();
  int requests = 0;
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async {
    requests++;
    await ready.future;
    return 'token';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestFirestore db;
  late TestAuth auth;
  late ApiService api;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.currentUser = null;
    db = TestFirestore();
    db.documents['academy_users/student'] = {
      'role': 'trainee',
      'isBlocked': false,
    };
    auth = TestAuth()..currentUser = TestUser('student');
    api = ApiService.forTesting(auth: auth, firestore: db);
  });
  tearDown(() async {
    api.stopMonitoring();
    ApiService.currentUser = null;
    await db.changes.close();
  });
  for (final failure in ['network', 'firestore', 'permission']) {
    test(
      'temporary $failure preserves identity and permits retry without password',
      () async {
        await api.saveUserToPrefs({'uid': 'student', 'role': 'trainee'});
        if (failure == 'network') {
          (auth.currentUser as TestUser).tokenError = FirebaseAuthException(
            code: 'network-request-failed',
          );
        } else {
          db.error = FirebaseException(
            plugin: 'cloud_firestore',
            code: failure == 'permission' ? 'permission-denied' : 'unavailable',
          );
        }
        await expectLater(
          api.tryAutoLogin(),
          throwsA(isA<SessionRestoreUnavailable>()),
        );
        expect(auth.signOutCalls, 0);
        expect(auth.currentUser?.uid, 'student');
        expect(ApiService.currentUser, isNull);
        expect(
          (await SharedPreferences.getInstance()).containsKey(
            'cached_user_data',
          ),
          true,
        );
        (auth.currentUser as TestUser).tokenError = null;
        db.error = null;
        expect(await api.tryAutoLogin(), true);
        expect(ApiService.currentUser?['role'], 'trainee');
      },
    );
  }
  testWidgets('temporary restore failure shows retry instead of login', (
    tester,
  ) async {
    final retry = Completer<bool>();
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          restoreSession: () {
            attempts++;
            return attempts == 1
                ? Future<bool>.error(const SessionRestoreUnavailable())
                : retry.future;
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pump();
    expect(attempts, 2);
    expect(find.text('إعادة المحاولة'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'profile connection failure after sign in preserves Firebase identity',
    () async {
      db.error = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
      );
      final result = await api.login('u@example.com', 'test-password');
      expect(result['success'], false);
      expect(auth.currentUser?.uid, 'u');
      expect(auth.signOutCalls, 0);
      expect(ApiService.currentUser, isNull);
    },
  );

  test('expired authentication is still signed out', () async {
    (auth.currentUser as TestUser).tokenError = FirebaseAuthException(
      code: 'user-token-expired',
    );
    expect(await api.tryAutoLogin(), false);
    expect(auth.signOutCalls, 1);
    expect(auth.currentUser, isNull);
  });
  test('concurrent restoration shares one token request', () async {
    final user = DelayedUser();
    auth.currentUser = user;
    final first = api.tryAutoLogin(), second = api.tryAutoLogin();
    expect(user.requests, 1);
    user.ready.complete();
    expect(await first, true);
    expect(await second, true);
  });
  test('explicit logout cannot be undone by pending restoration', () async {
    final user = DelayedUser();
    auth.currentUser = user;
    final pending = api.tryAutoLogin();
    await api.logout();
    user.ready.complete();
    expect(await pending, false);
    expect(ApiService.currentUser, isNull);
    expect(auth.currentUser, isNull);
  });
}
