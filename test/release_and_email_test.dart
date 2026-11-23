import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:drone_academy/screens/app_status_wrapper.dart';
import 'package:drone_academy/utils/app_version.dart';
import 'package:drone_academy/widgets/copyable_email.dart';

void main() {
  test(
    'versions compare numerically and build minimum applies only to matching versions',
    () {
      expect(AppVersion.compare('3.2.10', '3.2.9'), greaterThan(0));
      expect(AppVersion.below('3.2.0', '10', '3.2.1', 11), true);
      expect(AppVersion.below('3.2.1', '11', '3.2.1', 11), false);
      expect(AppVersion.below('3.2.1', '10', '3.2.1', 11), true);
      expect(AppVersion.below('3.2.2', '1', '3.2.1', 11), false);
      expect(AppVersion.below('3.2.1', '11', 'invalid', 11), false);
    },
  );
  for (final current in ['3.2.0', '3.2.1']) {
    testWidgets('version gate handles $current', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AppStatusWrapper(
            packageInfo: Future.value(
              PackageInfo(
                appName: 'Academy',
                packageName: 'com.drone.academy',
                version: current,
                buildNumber: current == '3.2.0' ? '10' : '11',
              ),
            ),
            configStream: Stream.value({
              'isEnabled': true,
              'minVersion': '3.2.1',
              'minBuildNumber': 11,
              'latestVersion': '3.2.1',
              'latestBuildNumber': 11,
              'updateRequired': true,
              'updateUrl': 'https://sh-da.web.app/downloads/test.apk',
            }),
            child: const Text('allowed-content'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('تحديث إجباري مطلوب'),
        current == '3.2.0' ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('allowed-content'),
        current == '3.2.1' ? findsOneWidget : findsNothing,
      );
    });
  }
  testWidgets('a release update blocks a route that was already open', (
    tester,
  ) async {
    final config = StreamController<Map<String, dynamic>>();
    final info = Future.value(
      PackageInfo(
        appName: 'Academy',
        packageName: 'com.drone.academy',
        version: '3.2.1',
        buildNumber: '11',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => AppStatusWrapper(
          configStream: config.stream,
          packageInfo: info,
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const Scaffold(body: Text('open-detail')),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    config.add({'isEnabled': true, 'minVersion': '3.2.1'});
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('open-detail'), findsOneWidget);
    config.add({
      'isEnabled': true,
      'minVersion': '3.2.2',
      'updateUrl': 'https://sh-da.web.app/downloads/test.apk',
    });
    await tester.pumpAndSettle();
    expect(find.text('تحديث إجباري مطلوب'), findsOneWidget);
    expect(find.text('open-detail'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(config.close());
  });
  testWidgets('clicking email copies it without opening its parent item', (
    tester,
  ) async {
    String? copied;
    var opened = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListTile(
            onTap: () => opened = true,
            subtitle: const CopyableEmail('test@example.com'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('test@example.com'));
    await tester.pump();
    expect(copied, 'test@example.com');
    expect(opened, false);
    expect(find.text('تم نسخ البريد الإلكتروني'), findsOneWidget);
  });
}
