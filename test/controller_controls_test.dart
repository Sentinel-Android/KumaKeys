import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/controller_model.dart';

void main() {
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk != null) {
      final font = File(
        '$sdk/engine/src/flutter/txt/third_party/fonts/Roboto-Regular.ttf',
      );
      if (font.existsSync()) {
        final loader = FontLoader('Roboto')
          ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())));
        await loader.load();
      }
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await icons.load();
    }
  });
  testWidgets(
    'independent touch pointers hold a button while moving and releasing a stick',
    (tester) async {
      (double, double) axis = (0, 0);
      bool held = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 150,
                  height: 150,
                  child: TouchStick(onChanged: (x, y) => axis = (x, y)),
                ),
                SizedBox(
                  width: 80,
                  height: 80,
                  child: TouchButton(label: 'A', onChanged: (v) => held = v),
                ),
              ],
            ),
          ),
        ),
      );
      final stick = await tester.startGesture(
            tester.getCenter(find.byType(TouchStick)),
            pointer: 1,
          ),
          button = await tester.startGesture(
            tester.getCenter(find.byType(TouchButton)),
            pointer: 2,
          );
      await stick.moveBy(const Offset(200, 0));
      await tester.pump();
      expect(axis.$1, closeTo(1, 1e-6));
      expect(held, true);
      await stick.cancel();
      await tester.pump();
      expect(axis, (0, 0));
      expect(held, true);
      await button.cancel();
      await tester.pump();
      expect(held, false);
    },
  );
  testWidgets('layout editor moves selected control inside canvas', (
    tester,
  ) async {
    final p = ControllerProfile(name: 'test'),
        before = ControllerProfile(name: 'test').landscape['south']!.x;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 400,
            child: ControllerCanvas(
              profile: p,
              editing: true,
              onSelect: (_) {},
              onChanged: () {},
            ),
          ),
        ),
      ),
    );
    await tester.drag(
      find.byKey(const ValueKey('edit-south')),
      const Offset(-50, 0),
    );
    expect(p.landscape['south']!.x, lessThan(before));
    expect(p.landscape['south']!.x, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'controller fits portrait and landscape; local test sends no Bluetooth reports',
    (tester) async {
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, (call) async {
            calls.add(call.method);
            return null;
          });
      for (final size in [
        const Size(390, 844),
        const Size(844, 390),
        const Size(1200, 750),
      ]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            home: ControllerPlayScreen(
              profile: ControllerProfile(name: 'Test'),
              session: 0,
              preview: true,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
      expect(calls.where((c) => c != 'setControllerFullscreen'), isEmpty);
      expect(calls.where((c) => c == 'setControllerFullscreen').length, 6);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, null);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
  testWidgets('native session change pauses controls and discards held input', (
    tester,
  ) async {
    var session = 9;
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, (call) async {
          calls.add(call);
          if (call.method == 'getState')
            return {'status': 'connected', 'session': session};
          return null;
        });
    await tester.pumpWidget(
      MaterialApp(
        home: ControllerPlayScreen(
          profile: ControllerProfile(name: 'Test'),
          session: 9,
        ),
      ),
    );
    await tester.pump();
    final g = await tester.startGesture(
      tester.getCenter(find.byType(TouchButton).first),
    );
    await tester.pump();
    expect(calls.any((c) => c.method == 'inputState'), true);
    session = 10;
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Resume'), findsOneWidget);
    expect(calls.any((c) => c.method == 'endControls'), true);
    final count = calls.where((c) => c.method == 'inputState').length;
    await g.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls.where((c) => c.method == 'inputState').length, count);
    await tester.pumpWidget(const SizedBox());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, null);
  });
  testWidgets('render portrait and landscape previews', (tester) async {
    final key = GlobalKey();
    for (final item in [
      ('portrait', const Size(432, 936)),
      ('landscape', const Size(936, 432)),
    ]) {
      tester.view.physicalSize = item.$2;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: ControllerPlayScreen(
              profile: ControllerProfile.preset('Nintendo'),
              session: 0,
              preview: true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() async {
        final image =
                await (key.currentContext!.findRenderObject()
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 1),
            file = File('build/previews/controller-${item.$1}.png');
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
