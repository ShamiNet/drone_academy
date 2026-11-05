import 'package:cached_network_image/cached_network_image.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:drone_academy/models/organization_tree.dart';
import 'package:drone_academy/models/organization_canvas_layout.dart';
import 'package:drone_academy/widgets/organization_cluster_canvas.dart';

void main() {
  final records = <Map<String, dynamic>>[
    {'id': 'a', 'name': 'Alpha'},
    {'id': 'b', 'name': 'Beta', 'parentId': 'a'},
    {'id': 'c', 'name': 'Gamma', 'parentId': 'a'},
    {'id': 'd', 'name': 'Delta'},
  ];
  final tree = OrganizationTree(records, people: false);
  for (final horizontal in [false, true]) {
    test(
      'forest layout covers every record without overlap horizontal=$horizontal',
      () {
        final layout = OrganizationCanvasLayout(tree, horizontal: horizontal);
        expect(layout.positions.length, 4);
        final boxes = layout.positions.values
            .map((p) => p & layout.cardSize)
            .toList();
        for (var i = 0; i < boxes.length; i++) {
          for (var j = i + 1; j < boxes.length; j++) {
            expect(boxes[i].overlaps(boxes[j]), false);
          }
        }
        expect(
          horizontal
              ? layout.positions['b']!.dx > layout.positions['a']!.dx
              : layout.positions['b']!.dy > layout.positions['a']!.dy,
          true,
        );
      },
    );
  }
  test('collapse, branch focus and bounded visual offsets preserve source', () {
    expect(
      OrganizationCanvasLayout(tree, collapsed: {'a'}).positions.keys,
      unorderedEquals(['a', 'd']),
    );
    expect(
      OrganizationCanvasLayout(tree, focus: 'a').positions.keys,
      unorderedEquals(['a', 'b', 'c']),
    );
    final layout = OrganizationCanvasLayout(
      tree,
      offsets: {'b': const Offset(-99999, 99999)},
    );
    expect(layout.positions['b'], const Offset(24, 30000));
    expect(records[1]['parentId'], 'a');
  });
  test('radial forest preserves all nodes and prevents overlapping cards', () {
    final layout = OrganizationCanvasLayout(tree, radial: true);
    expect(layout.positions.keys, unorderedEquals(['a', 'b', 'c', 'd']));
    final boxes = layout.positions.values
        .map((p) => p & layout.cardSize)
        .toList();
    for (var i = 0; i < boxes.length; i++) {
      for (var j = i + 1; j < boxes.length; j++) {
        expect(boxes[i].overlaps(boxes[j]), false);
      }
    }
    final center = layout.positions['a']!;
    expect(
      (layout.positions['b']! - center).distance,
      closeTo((layout.positions['c']! - center).distance, .001),
    );
  });
  testWidgets('visual drag moves a whole branch locally and undo restores it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = TransformationController();
    addTearDown(controller.dispose);
    var proposals = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrganizationClusterCanvas(
            initialRadial: false,
            records: records,
            people: false,
            controller: controller,
            captureKey: GlobalKey(),
            contentKey: GlobalKey(),
            viewportKey: GlobalKey(),
            autoFit: false,
            layoutKey: 'test-layout',
            onNodeTap: (_) {},
            onReparent: (_, _, _) async {
              proposals++;
              return false;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('تنسيق'));
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(find.byKey(const Key('cluster-node-a')));
    final childBefore = tester.getTopLeft(
      find.byKey(const Key('cluster-node-b')),
    );
    final gesture = await tester.startGesture(before + const Offset(50, 60));
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveBy(const Offset(80, 60));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('cluster-node-a'))),
      before + const Offset(80, 60),
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('cluster-node-b'))),
      childBefore + const Offset(80, 60),
    );
    await tester.ensureVisible(find.byTooltip('حفظ التنسيق على الجهاز'));
    await tester.tap(find.byTooltip('حفظ التنسيق على الجهاز'));
    await tester.pumpAndSettle();
    final saved =
        jsonDecode(
              (await SharedPreferences.getInstance()).getString('test-layout')!,
            )
            as Map;
    expect(saved['offsets']['a'], [80.0, 60.0]);
    expect(saved['offsets']['b'], [80.0, 60.0]);
    expect(proposals, 0);
    expect(records[1]['parentId'], 'a');
    await tester.tap(find.byTooltip('تراجع عن التنسيق'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(const Key('cluster-node-a'))), before);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'reparent drag proposes destination without changing records; cycles rejected',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = TransformationController();
      addTearDown(controller.dispose);
      final proposals = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrganizationClusterCanvas(
              initialRadial: false,
              records: records,
              people: false,
              controller: controller,
              captureKey: GlobalKey(),
              contentKey: GlobalKey(),
              viewportKey: GlobalKey(),
              autoFit: false,
              onNodeTap: (_) {},
              onReparent: (_, entry, parent) async {
                proposals.add('${entry.id}:$parent');
                return false;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('ربط'));
      await tester.pumpAndSettle();
      Future<void> drag(String from, String to) async {
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(Key('cluster-node-$from'))),
        );
        await tester.pump(const Duration(milliseconds: 700));
        await gesture.moveTo(
          tester.getCenter(find.byKey(Key('cluster-node-$to'))),
        );
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
      }

      await drag('a', 'b');
      expect(proposals, isEmpty);
      await drag('b', 'd');
      expect(proposals, ['b:d']);
      expect(records[1]['parentId'], 'a');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('compact RTL viewport supports large text without overflow', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = TransformationController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(2),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: OrganizationClusterCanvas(
                initialRadial: true,
                records: records,
                people: false,
                controller: controller,
                captureKey: GlobalKey(),
                contentKey: GlobalKey(),
                viewportKey: GlobalKey(),
                onNodeTap: (_) {},
                onReparent: (_, _, _) async => false,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'dense forest opens with readable names and animated overview can return to reading',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = TransformationController();
      addTearDown(controller.dispose);
      final dense = <Map<String, dynamic>>[
        {'id': 'root', 'displayName': 'Owner', 'role': 'owner'},
        for (var i = 0; i < 200; i++)
          {
            'id': 'p$i',
            'displayName': 'Person $i',
            'parentId': 'root',
            'role': 'trainee',
          },
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrganizationClusterCanvas(
              records: dense,
              people: true,
              controller: controller,
              captureKey: GlobalKey(),
              contentKey: GlobalKey(),
              viewportKey: GlobalKey(),
              onNodeTap: (_) {},
              onReparent: (_, _, _) async => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final readable = controller.value.entry(0, 0).abs();
      expect(readable, greaterThan(.7));
      await tester.ensureVisible(find.byTooltip('احتواء الخريطة'));
      await tester.tap(find.byTooltip('احتواء الخريطة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.value.entry(0, 0).abs(), lessThan(readable));
      await tester.pumpAndSettle();
      expect(controller.value.entry(0, 0).abs(), lessThan(.1));
      await tester.ensureVisible(find.byTooltip('قراءة الأسماء'));
      await tester.tap(find.byTooltip('قراءة الأسماء'));
      await tester.pumpAndSettle();
      expect(controller.value.entry(0, 0).abs(), closeTo(readable, .001));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'edge dragging pans the camera and stops when released without server writes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = TransformationController();
      addTearDown(controller.dispose);
      final viewport = GlobalKey();
      var proposals = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrganizationClusterCanvas(
              records: records,
              people: false,
              initialRadial: false,
              autoFit: false,
              controller: controller,
              captureKey: GlobalKey(),
              contentKey: GlobalKey(),
              viewportKey: viewport,
              onNodeTap: (_) {},
              onReparent: (_, _, _) async {
                proposals++;
                return false;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('تنسيق'));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('cluster-node-a'))),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final bounds = tester.getRect(find.byKey(viewport));
      await gesture.moveTo(Offset(bounds.right - 10, bounds.center.dy));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(controller.value.entry(0, 3), lessThan(-10));
      await gesture.up();
      await tester.pumpAndSettle();
      final stopped = controller.value.clone();
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.value, stopped);
      expect(proposals, 0);
      expect(records[1]['parentId'], 'a');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'profile photos use cached bounded thumbnails and provide loading/error fallbacks',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = TransformationController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OrganizationClusterCanvas(
              records: const [
                {
                  'id': 'photo',
                  'displayName': 'Profile',
                  'photoUrl': 'https://example.invalid/avatar.jpg',
                },
              ],
              people: true,
              autoFit: false,
              controller: controller,
              captureKey: GlobalKey(),
              contentKey: GlobalKey(),
              viewportKey: GlobalKey(),
              onNodeTap: (_) {},
              onReparent: (_, _, _) async => false,
            ),
          ),
        ),
      );
      final photo = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(photo.width, 48);
      expect(photo.height, 48);
      expect(photo.memCacheWidth, 144);
      expect(photo.memCacheHeight, 144);
      expect(photo.placeholder, isNotNull);
      expect(photo.errorWidget, isNotNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
