import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/main.dart';

void main() {
  const channel = MethodChannel('dev.aditusan.devicecontroller/control');
  late List<MethodCall> calls;
  var status = 'advertising';
  var visible = true;
  var linked = false;
  var retryAddress = '';
  var adError = '';
  var remembered = false;
  setUp(() {
    calls = [];
    remembered = false;
    adError = '';
    retryAddress = '';
    linked = false;
    status = 'waiting';
    visible = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'stop') status = 'idle';
          if (call.method == 'start') status = 'waiting';
          if (call.method == 'resumeReceiver') status = 'connecting';
          if (call.method == 'discoverable') {
            visible = true;
            status = 'advertising';
          }
          if (call.method == 'connect' && adError.isNotEmpty) {
            throw PlatformException(code: 'input', message: adError);
          }
          if (call.method == 'connect') status = 'connecting';
          if (call.method == 'hideController') visible = false;
          if (call.method == 'getState') {
            return {
              'status': status,
              'session': 1,
              if (remembered) 'lastReceiverAddress': 'AA:BB:CC:DD:EE:FF',
              if (remembered) 'lastReceiverName': 'OnePlus 7',
              'deviceName': 'My PC',
              'peerName': status == 'connected' ? 'OnePlus 7' : '',
              'discoverable': visible,
              'advertisementError': adError,
              'advertisementStatus': adError.isEmpty ? 'Started' : 'Aborted',
              'inputRetryAddress': retryAddress,
              'targetAddress': status == 'connecting' ? 'AA:BB' : '',
              'pairedDevices': [
                {
                  'name': 'Galaxy',
                  'address': 'CC:DD',
                  'connected': false,
                  'classicOnly': true,
                },
                {
                  'name': 'OnePlus 7',
                  'linked': linked,
                  'address': 'AA:BB',
                  'connected': status == 'connected',
                },
              ],
            };
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  for (final resume in [true, false]) {
    testWidgets(
      'After Stop use ${resume ? "saved receiver" : "quiet startup"}',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        status = 'connected';
        remembered = true;
        await tester.pumpWidget(const ControllerApp());
        await tester.pump();
        await tester.tap(find.text('Stop controller'));
        await tester.pump();
        expect(find.text('Enable & reconnect'), findsOneWidget);
        expect(find.text('Enable only'), findsOneWidget);
        expect(find.textContaining('Reconnect to OnePlus 7'), findsOneWidget);
        expect(calls.any((c) => c.method == 'resumeReceiver'), isFalse);
        await tester.tap(
          find.text(resume ? 'Enable & reconnect' : 'Enable only'),
        );
        await tester.pump();
        expect(
          calls.where((c) => c.method == 'resumeReceiver').length,
          resume ? 1 : 0,
        );
        expect(calls.where((c) => c.method == 'start').length, resume ? 0 : 1);
        expect(calls.any((c) => c.method == 'discoverable'), isFalse);
        expect(find.text('Enable & reconnect'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
  testWidgets(
    'Windows discovery, paired receiver refresh and reconnect use native actions',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const ControllerApp());
      await tester.pump();
      expect(find.text('WAITING'), findsOneWidget);
      expect(calls.any((c) => c.method == 'discoverable'), isFalse);
      await tester.tap(find.text('Make discoverable'));
      await tester.pump();
      expect(calls.any((c) => c.method == 'discoverable'), isTrue);
      expect(find.text('Extend discovery'), findsOneWidget);
      await tester.ensureVisible(find.text('Paired devices'));
      await tester.pumpAndSettle();
      expect(find.text('OnePlus 7'), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh paired devices'));
      await tester.pump();
      expect(calls.any((c) => c.method == 'refreshPairedDevices'), isTrue);
      await tester.ensureVisible(find.text('Connect'));
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(calls.where((c) => c.method == 'connect').single.arguments, {
        'address': 'AA:BB',
      });
      expect(find.text('Waiting…'), findsOneWidget);
      expect(find.text('Connected for controller input'), findsNothing);
      await tester.ensureVisible(find.text('Stop controller'));
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Stop controller'),
            )
            .onPressed,
        isNotNull,
      );
      status = 'connected';
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.ensureVisible(find.text('Connected for controller input'));
      expect(find.text('Connected for controller input'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'Classic entry requests discovery without opening a client connection',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const ControllerApp());
      await tester.pump();
      await tester.ensureVisible(find.text('Paired devices'));
      await tester.pumpAndSettle();
      expect(find.text('Classic Bluetooth only'), findsOneWidget);
      await tester.ensureVisible(find.text('Pair controller'));
      await tester.tap(find.text('Pair controller'));
      await tester.pump();
      expect(
        calls.where((call) => call.method == 'discoverable'),
        hasLength(1),
      );
      expect(calls.any((call) => call.method == 'connect'), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets('Linked LE row can retry input until reports are subscribed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    linked = true;
    status = 'advertising';
    visible = true;
    await tester.pumpWidget(const ControllerApp());
    await tester.pump();
    await tester.ensureVisible(find.text('Paired devices'));
    await tester.pumpAndSettle();
    expect(find.text('Bluetooth linked · waiting for input'), findsOneWidget);
    expect(find.text('Connected for controller input'), findsNothing);
    await tester.ensureVisible(find.text('Retry input'));
    await tester.tap(find.text('Retry input'));
    await tester.pump();
    expect(calls.where((c) => c.method == 'connect').single.arguments, {
      'address': 'AA:BB',
    });
    expect(
      calls.any((c) => c.method == 'stop' || c.method == 'discoverable'),
      isFalse,
    );
    expect(find.text('Waiting…'), findsOneWidget);
    status = 'connected';
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Connected for controller input'), findsOneWidget);
    expect(find.text('Retry input'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  testWidgets(
    'After a live retry the receiver gets reconnect guidance until the link drops',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      linked = true;
      status = 'advertising';
      visible = true;
      retryAddress = 'AA:BB';
      await tester.pumpWidget(const ControllerApp());
      await tester.pump();
      await tester.ensureVisible(find.text('Paired devices'));
      await tester.pumpAndSettle();
      expect(
        find.text('Reconnect from this receiver’s Bluetooth settings'),
        findsOneWidget,
      );
      expect(find.text('Retry input'), findsNothing);
      expect(find.text('Connected for controller input'), findsNothing);
      expect(find.text('Pair controller'), findsOneWidget);
      linked = false;
      retryAddress = '';
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(
        find.text('Reconnect from this receiver’s Bluetooth settings'),
        findsNothing,
      );
      expect(find.text('Connect'), findsOneWidget);
      expect(
        calls.any((c) => c.method == 'connect' || c.method == 'stop'),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets('Windows recovery clears the previous advertising failure', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const warning = 'Advertising is no longer active.';
    adError = warning;
    await tester.pumpWidget(const ControllerApp());
    await tester.pump();
    await tester.ensureVisible(find.text('Paired devices'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Connect'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(calls.any((call) => call.method == 'connect'), isTrue);
    final problem = find.byWidgetPredicate(
      (w) => w is SelectableText && w.data == warning,
    );
    expect(problem, findsOneWidget);
    visible = true;
    adError = '';
    status = 'advertising';
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(problem, findsNothing);
    expect(find.text('Connected for controller input'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  testWidgets('The receiver name follows actual input across reconnects', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    visible = true;
    status = 'advertising';
    linked = true;
    await tester.pumpWidget(const ControllerApp());
    await tester.pumpAndSettle();
    final label = find.text('Receiving device: OnePlus 7');
    expect(label, findsNothing);
    for (final next in ['connected', 'advertising', 'connected']) {
      status = next;
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(label, next == 'connected' ? findsOneWidget : findsNothing);
    }
    expect(
      calls.any((c) => c.method == 'stop' || c.method == 'discoverable'),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  testWidgets('Rename PC opens Windows name settings, not Bluetooth settings', (
    tester,
  ) async {
    await tester.pumpWidget(const ControllerApp());
    await tester.pump();
    await tester.ensureVisible(find.text('Rename PC'));
    await tester.tap(find.text('Rename PC'));
    await tester.pumpAndSettle();
    expect(find.text('Change PC Bluetooth name'), findsOneWidget);
    await tester.tap(find.text('Open rename settings'));
    await tester.pumpAndSettle();
    expect(calls.any((c) => c.method == 'openDeviceNameSettings'), isTrue);
    expect(calls.any((c) => c.method == 'openBluetoothSettings'), isFalse);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
