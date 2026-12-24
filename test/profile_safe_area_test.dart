import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/controller_model.dart';

void main() {
  testWidgets(
    'layout, sticks and mapping controls stay above and beside system navigation',
    (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, (call) async => null);
      tester.view.devicePixelRatio = 1;
      for (final size in [const Size(432, 936), const Size(936, 432)]) {
        tester.view.physicalSize = size;
        final store = ProfileStore.defaults();
        const insets = EdgeInsets.only(bottom: 48, right: 32);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(padding: insets, viewPadding: insets),
              child: child!,
            ),
            home: ProfileEditor(
              profile: store.profiles[store.selected],
              store: store,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final viewport = tester.getRect(find.byType(TabBarView));
        expect(viewport.bottom, lessThanOrEqualTo(size.height - 48));
        expect(viewport.right, lessThanOrEqualTo(size.width - 32));
        await tester.tap(find.text('Mappings'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(ValueKey('mapping-${allActions.last}')),
          400,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        final edit = find.byKey(ValueKey('mapping-${allActions.last}'));
        expect(
          tester.getBottomRight(edit).dy,
          lessThanOrEqualTo(size.height - 48),
        );
        expect(edit.hitTestable(), findsOneWidget);
        await tester.tap(edit);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, null);
    },
  );
}
