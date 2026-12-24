import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/controller_model.dart';

void main() {
  testWidgets(
    'controller output remains configurable, saved and used when opening controls',
    (tester) async {
      final calls = <MethodCall>[];
      final store = ProfileStore.defaults()..selectLayout('Citra');
      String saved = store.encode();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, (call) async {
            calls.add(call);
            if (call.method == 'loadProfiles') return saved;
            if (call.method == 'saveProfiles')
              saved = (call.arguments as Map)['json'] as String;
            if (call.method == 'getState')
              return {'status': 'connected', 'session': 1};
            return null;
          });
      tester.view.physicalSize = const Size(1000, 1000);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ControllerPanel(connected: true, onEnter: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Layout & mappings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mappings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keyboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final restored = ProfileStore.decode(saved);
      expect(restored.profiles[restored.selected].style, 'Citra');
      expect(restored.profiles[restored.selected].mode, OutputMode.keyboard);
      await tester.tap(find.text('Open controller'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(calls.firstWhere((c) => c.method == 'beginControls').arguments, {
        'mode': 'keyboard',
      });
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, null);
    },
  );
}
