import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/screens/user_blocking_screen.dart';
import 'support/firebase_fakes.dart';

class BlockingApi extends ApiService {
  BlockingApi()
    : super.forTesting(auth: TestAuth(), firestore: TestFirestore());
  final records = <Map<String, dynamic>>[
    {'uid': 'root', 'displayName': 'Owner', 'role': 'owner'},
    {
      'uid': 'student',
      'displayName':
          'Student with a very long name that must fit without overflowing',
      'email': 'qa@example.invalid',
      'role': 'trainee',
      'isBlocked': false,
      'lastDeviceId': 'academy_android_${List.filled(64, 'a').join()}',
    },
  ];
  int calls = 0;
  Completer<void>? pending;
  final devices = <String>{};
  @override
  Future<List<dynamic>> getUsers({bool forceRefresh = false}) async {
    expect(forceRefresh, true);
    return records.map((u) => Map<String, dynamic>.of(u)).toList();
  }

  @override
  Future<Set<String>> blockedAcademyDeviceIds() async => Set.of(devices);
  @override
  Future<void> setUserBlocked(
    String uid,
    bool blocked, {
    String reason = '',
  }) async {
    calls++;
    if (pending != null) await pending!.future;
    records.firstWhere((u) => u['uid'] == uid)['isBlocked'] = blocked;
  }

  @override
  Future<void> setDeviceBlocked(
    String id,
    bool blocked, {
    String reason = '',
  }) async {
    calls++;
    if (blocked) {
      devices.add(id);
    } else {
      devices.remove(id);
    }
  }
}

Future<void> mount(WidgetTester tester, BlockingApi api) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: UserBlockingScreen(apiService: api),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('owner is protected and narrow rows do not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 2100);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = BlockingApi();
    await mount(tester, api);
    expect(
      tester.widget<Switch>(find.byKey(const Key('block-user-root'))).onChanged,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'cancel keeps state and confirmation immediately refreshes switch and count',
    (tester) async {
      final api = BlockingApi();
      await mount(tester, api);
      await tester.tap(find.byKey(const Key('block-user-student')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(api.calls, 0);
      await tester.tap(find.byKey(const Key('block-user-student')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-block-action')));
      await tester.pumpAndSettle();
      expect(api.calls, 1);
      expect(
        tester
            .widget<Switch>(find.byKey(const Key('block-user-student')))
            .value,
        false,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('blocking-counts'))).data,
        contains('1'),
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('block-user-student')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-block-action')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Switch>(find.byKey(const Key('block-user-student')))
            .value,
        true,
      );
    },
  );
  testWidgets('pending change disables action and duplicate execution', (
    tester,
  ) async {
    final api = BlockingApi()..pending = Completer<void>();
    await mount(tester, api);
    await tester.tap(find.byKey(const Key('block-user-student')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-block-action')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(api.calls, 1);
    expect(find.byKey(const Key('block-user-student')), findsNothing);
    api.pending!.complete();
    await tester.pumpAndSettle();
    expect(api.calls, 1);
  });
  testWidgets('device action confirms and updates blocked device count', (
    tester,
  ) async {
    final api = BlockingApi();
    await mount(tester, api);
    await tester.tap(find.byKey(const Key('block-device-student')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-block-action')));
    await tester.pumpAndSettle();
    expect(api.devices.length, 1);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('block-device-student')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-block-action')));
    await tester.pumpAndSettle();
    expect(api.devices, isEmpty);
  });
}
