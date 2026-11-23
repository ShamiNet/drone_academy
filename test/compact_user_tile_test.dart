import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drone_academy/widgets/compact_user_tile.dart';

void main() {
  testWidgets('compact RTL card fits narrow screens and enlarged Arabic text', (
    tester,
  ) async {
    for (final width in [320.0, 600.0]) {
      await tester.binding.setSurfaceSize(Size(width, 600));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 600),
              textScaler: TextScaler.linear(1.5),
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: CompactUserTile(
                  id: 'test',
                  name: 'محمد عبد الرحمن صاحب الاسم الطويل',
                  email: 'long.email@example.com',
                  photoUrl: '',
                  roleLabel: 'المشرف العام',
                  roleColor: Colors.orange,
                  badges: const [
                    Text('اللواء الثالث'),
                    Text('الوحدة'),
                    Text('اللقب'),
                  ],
                  onTap: () {},
                  onAvatarTap: () {},
                  onLongPress: () {},
                  onPermissions: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.text('المشرف العام')).dy,
        greaterThan(tester.getBottomLeft(find.byIcon(Icons.person)).dy),
      );
    }
    await tester.binding.setSurfaceSize(null);
  });
  testWidgets('profile, photo and permissions retain separate actions', (
    tester,
  ) async {
    var action = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CompactUserTile(
            id: 'test',
            name: 'اسم المستخدم',
            email: 'test@example.com',
            photoUrl: '',
            roleLabel: 'متدرب',
            roleColor: Colors.green,
            badges: const [],
            onTap: () => action = 'profile',
            onAvatarTap: () => action = 'photo',
            onLongPress: () => action = 'options',
            onPermissions: () => action = 'permissions',
          ),
        ),
      ),
    );
    await tester.longPress(find.text('اسم المستخدم'));
    expect(action, 'options');
    await tester.pumpAndSettle();
    await tester.tap(find.text('اسم المستخدم'));
    expect(action, 'profile');
    await tester.tap(find.byIcon(Icons.person));
    expect(action, 'photo');
    await tester.tap(find.byTooltip('صلاحيات المستخدم'));
    expect(action, 'permissions');
  });
}
