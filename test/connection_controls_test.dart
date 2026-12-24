import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/main.dart';

void main() {
  const channel = MethodChannel('dev.aditusan.devicecontroller/control');
  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets('simplified controls and automatic hardware check', (
      tester,
    ) async {
      final calls = <MethodCall>[];
      var checked = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'checkBluetoothHardware') checked = true;
            if (call.method == 'getState')
              return {
                'status': platform == TargetPlatform.windows
                    ? 'idle'
                    : 'connected',
                'session': 1,
                'deviceName': 'Controller',
                'pairedDevices': <dynamic>[],
                if (checked) 'hardwareResult': 'Peripheral=True; Radio=On',
              };
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      await tester.pumpWidget(const ControllerApp());
      await tester.pump();
      expect(find.text('Disconnect'), findsNothing);
      expect(find.text('Hide from new devices'), findsNothing);
      if (platform == TargetPlatform.windows) {
        await tester.scrollUntilVisible(
          find.text('Check PC Bluetooth hardware'),
          400,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Check PC Bluetooth hardware'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Check PC Bluetooth hardware'));
        await tester.pump();
        expect(
          calls.where((c) => c.method == 'checkBluetoothHardware').length,
          1,
        );
        expect(calls.any((c) => c.method == 'start'), isFalse);
      } else {
        await tester.drag(find.byType(ListView).first, const Offset(0, -1800));
        await tester.pumpAndSettle();
        expect(find.text('Check PC Bluetooth hardware'), findsNothing);
        expect(find.text('Copy diagnostics'), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }, variant: TargetPlatformVariant.only(platform));
  }
}
