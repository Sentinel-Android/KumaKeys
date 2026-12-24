import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/pc_gamepad.dart';
import 'package:device_controller/pc_gamepad_model.dart';
import 'package:device_controller/pc_gamepad_session.dart';
import 'package:device_controller/controller_controls.dart'
    show controllerChannel;

void main() {
  testWidgets(
    'Offline test highlights the existing mapping rows and stops on focus loss',
    (t) async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, (call) async {
            calls.add(call.method);
            if (call.method == 'loadPcGamepadProfiles')
              return PcGamepadStore.defaults().encode();
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(controllerChannel, null),
      );
      t.view.physicalSize = const Size(1200, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PcGamepadPanel(
                connected: false,
                selected: true,
                onEnter: () {},
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Test controls'));
      await t.pumpAndSettle();
      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.text('Stop test'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-south')), findsOneWidget);
      await t.sendKeyDownEvent(
        LogicalKeyboardKey.keyX,
        physicalKey: PhysicalKeyboardKey.keyX,
      );
      await t.sendKeyDownEvent(
        LogicalKeyboardKey.keyW,
        physicalKey: PhysicalKeyboardKey.keyW,
      );
      await t.pump();
      for (final a in ['south', 'leftUp']) {
        expect(
          t.widget<Chip>(find.byKey(ValueKey('active-$a'))).backgroundColor,
          isNotNull,
        );
      }
      await t.sendKeyUpEvent(
        LogicalKeyboardKey.keyX,
        physicalKey: PhysicalKeyboardKey.keyX,
      );
      await t.pump();
      expect(
        t
            .widget<Chip>(find.byKey(const ValueKey('active-south')))
            .backgroundColor,
        isNull,
      );
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('map-leftUp')), findsOneWidget);
      await t.sendKeyUpEvent(
        LogicalKeyboardKey.keyW,
        physicalKey: PhysicalKeyboardKey.keyW,
      );
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(
        calls.where(
          (x) => ['beginControls', 'inputState', 'endControls'].contains(x),
        ),
        isEmpty,
      );
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      expect(
        calls.where(
          (x) => ['beginControls', 'inputState', 'endControls'].contains(x),
        ),
        isEmpty,
      );
      expect(t.takeException(), isNull);
    },
  );

  test('Local testing uses draft mappings and modifiers without owning receiver output', () async {
    final calls = <String>[];
    final s = PcGamepadSession((method, args) async {
      calls.add(method);
      return null;
    });
    final p = PcGamepadProfile(
      name: 'Draft',
      bindings: {...edenPcKeyboardBindings, 'south': 6},
    );
    await s.start(p, test: true);
    s.key(6, true);
    s.key(26, true);
    expect(s.pressed('south'), isTrue);
    expect(s.pressed('leftUp'), isTrue);
    expect(s.input!.axis(true).$2, -1);
    s.key(225, true);
    expect(s.pressed('leftModifier'), isTrue);
    expect(s.input!.axis(true).$2, -.5);
    await s.stop();
    expect(s.input!.physicalKeys, isEmpty);
    await s.start(p, test: true);
    expect(s.pressed('south'), isFalse);
    s.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);
  });
}
