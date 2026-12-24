import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/main.dart';

void main() {
  const channel = MethodChannel('dev.aditusan.devicecontroller/control');
  late List<MethodCall> calls;
  var status = 'connected';
  var session = 1;
  setUp(() {
    calls = [];
    status = 'connected';
    session = 1;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'getState') {
            return {
              'status': status,
              'session': session,
              'deviceName': 'Test keyboard',
              'message': 'Ready',
              'sentCount': 0,
              'pairedDevices': [],
            };
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  testWidgets('narrow and desktop layouts remain scrollable without overflow', (
    tester,
  ) async {
    for (final size in const [Size(390, 844), Size(1200, 900)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const ControllerApp());
      await tester.pump();
      expect(find.text('Connect. Play. Create.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  testWidgets('explicit typing sends edits and rejects unsupported text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1300);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const ControllerApp());
    await tester.pump();
    await tester.tap(find.text('Keyboard'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Use PC keyboard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use PC keyboard'));
    await tester.pump();
    final input = find.byType(TextField);
    await tester.enterText(input, 'Aa!');
    await tester.pump();
    expect(calls.where((c) => c.method == 'edit').last.arguments, {
      'deletes': 0,
      'text': 'Aa!',
      'modifiers': 0,
      'session': 1,
    });
    await tester.enterText(input, '');
    await tester.pump();
    expect(calls.where((c) => c.method == 'edit').last.arguments, {
      'deletes': 1,
      'text': '',
      'modifiers': 0,
      'session': 1,
    });
    final count = calls.where((c) => c.method == 'edit').length;
    await tester.enterText(input, 'Aa😀');
    await tester.pump();
    expect(calls.where((c) => c.method == 'edit').length, count);
    status = 'waiting';
    session++;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(tester.widget<TextField>(input).enabled, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
