import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:drone_academy/utils/drawer_catalog.dart';
import 'package:drone_academy/utils/update_delivery.dart';
import 'package:drone_academy/utils/app_permissions.dart';

void main() {
  testWidgets(
    'vertical scrolling frees header space and hides add action, reverse restores both',
    (tester) async {
      final key = GlobalKey<ScaffoldState>();
      await tester.pumpWidget(
        MaterialApp(
          home: ScrollAwareScaffold(
            child: Scaffold(
              key: key,
              appBar: AppBar(title: const Text('Page header')),
              drawer: const Drawer(child: Text('drawer content')),
              floatingActionButton: FloatingActionButton(
                onPressed: () {},
                child: const Icon(Icons.add),
              ),
              body: ListView.builder(
                itemCount: 100,
                itemExtent: 70,
                itemBuilder: (_, i) => Text('item $i'),
              ),
            ),
          ),
        ),
      );
      final before = tester.getTopLeft(find.byType(ListView)).dy;
      await tester.drag(find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byType(ListView)).dy,
        lessThan(before - 40),
      );
      final ignore = tester.widgetList<IgnorePointer>(
        find.ancestor(
          of: find.byType(FloatingActionButton),
          matching: find.byType(IgnorePointer),
        ),
      );
      expect(ignore.any((widget) => widget.ignoring), true);
      await tester.drag(find.byType(ListView), const Offset(0, 80));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(ListView)).dy, closeTo(before, 1));
      key.currentState!.openDrawer();
      await tester.pumpAndSettle();
      expect(find.text('drawer content'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('horizontal navigation does not hide headers', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ScrollAwareScaffold(
          child: Scaffold(
            appBar: AppBar(title: const Text('header')),
            body: ListView(
              scrollDirection: Axis.horizontal,
              children: const [SizedBox(width: 1500)],
            ),
          ),
        ),
      ),
    );
    final before = tester.getTopLeft(find.byType(ListView)).dy;
    await tester.drag(find.byType(ListView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(ListView)).dy, before);
  });
  testWidgets(
    'nested page header and add button respond to same list without losing state',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ScrollAwareScaffold(
            child: Scaffold(
              appBar: AppBar(title: const Text('outer')),
              body: ScrollAwareScaffold(
                child: Scaffold(
                  appBar: AppBar(title: const Text('inner')),
                  floatingActionButton: FloatingActionButton(
                    onPressed: () {},
                    child: const Icon(Icons.add),
                  ),
                  body: ListView.builder(
                    controller: controller,
                    itemExtent: 70,
                    itemCount: 100,
                    itemBuilder: (_, i) => Text('row $i'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final before = tester.getTopLeft(find.byType(ListView)).dy;
      await tester.drag(find.byType(ListView), const Offset(0, -280));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byType(ListView)).dy,
        lessThan(before - 90),
      );
      expect(controller.offset, greaterThan(100));
      await tester.drag(find.byType(ListView), const Offset(0, 80));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(ListView)).dy, closeTo(before, 1));
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'drawer customization cannot authorize restricted pages or unknown routes',
    () {
      const trainee = {
        'role': 'trainee',
        'permissions': {AppPermissions.viewTasks: true},
      };
      expect(DrawerCatalog.find('/owner_hub')!.allowed(trainee), false);
      expect(DrawerCatalog.find('/manage_users')!.allowed(trainee), false);
      expect(DrawerCatalog.find('/my_tasks')!.allowed(trainee), true);
      expect(DrawerCatalog.find('/terminology')!.allowed(trainee), false);
      expect(
        DrawerCatalog.find(
          '/owner_hub',
        )!.allowed({'role': 'trainee', 'email': 'kloklop8@gmail.com'}),
        true,
      );
      final parsed = DrawerCatalog.parse([
        {'route': '/unknown', 'label': 'Forged'},
        {'route': '/my_tasks', 'label': 'مهماتي'},
        {'route': '/my_tasks', 'label': 'Duplicate'},
        {'route': '/notifications', 'enabled': false},
      ]);
      expect(parsed.length, 2);
      expect(parsed.first['label'], 'مهماتي');
      expect(parsed.last['enabled'], false);
    },
  );
  test(
    'latest shared APK is opt-in for member updates and manual URL remains independent',
    () {
      const apk = 'https://sh-da.web.app/downloads/new.apk';
      expect(UpdateDelivery.memberUrl({'latestApkUrl': apk}), isEmpty);
      expect(
        UpdateDelivery.memberUrl({
          'latestApkUrl': apk,
          'usePublishedApkForUpdate': true,
        }),
        apk,
      );
      expect(
        UpdateDelivery.memberUrl({
          'latestApkUrl': apk,
          'usePublishedApkForUpdate': false,
          'updateUrl': 'https://example.com/manual.apk',
        }),
        'https://example.com/manual.apk',
      );
      expect(
        UpdateDelivery.memberUrl({'updateUrl': 'javascript:bad'}),
        isEmpty,
      );
    },
  );
}
