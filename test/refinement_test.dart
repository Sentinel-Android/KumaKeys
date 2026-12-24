import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/control_options.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/controller_model.dart';
import 'package:device_controller/layout_editor.dart';
import 'package:device_controller/main.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
      'ControllerSymbols',
    )..addFont(rootBundle.load('assets/fonts/DejaVuSans.ttf'))).load();
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk != null) {
      final font = File(
        '$sdk/engine/src/flutter/txt/third_party/fonts/Roboto-Regular.ttf',
      );
      await (FontLoader('Roboto')..addFont(
            Future.value(ByteData.sublistView(font.readAsBytesSync())),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  testWidgets(
    'canvas ignores camera safe-area padding and rotation auto-releases without Resume',
    (tester) async {
      tester.view.physicalSize = const Size(1536, 704);
      tester.view.devicePixelRatio = 1;
      final calls = <MethodCall>[];
      var session = 1;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, (call) async {
            calls.add(call);
            if (call.method == 'beginControls') session++;
            if (call.method == 'getState')
              return {'status': 'connected', 'session': session};
            return null;
          });
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(padding: const EdgeInsets.only(left: 64)),
            child: child!,
          ),
          home: ControllerPlayScreen(
            profile: ControllerProfile.preset('Strato'),
            session: 1,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      final shoulder = tester.getCenter(
        find.byKey(const ValueKey('control-l1')),
      );
      expect(shoulder.dx, closeTo(153.6, .1));
      final finger = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('control-east'))),
      );
      await tester.pump();
      tester.view.physicalSize = const Size(704, 1536);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Resume'), findsNothing);
      expect(find.text('No portrait layout yet'), findsOneWidget);
      expect(calls.where((c) => c.method == 'endControls'), isNotEmpty);
      expect(calls.where((c) => c.method == 'beginControls'), isNotEmpty);
      final count = calls.where((c) => c.method == 'inputState').length;
      await finger.up();
      await tester.pump();
      expect(calls.where((c) => c.method == 'inputState').length, count);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, null);
    },
  );

  testWidgets(
    'New and saved layouts live in mappings; New uses defaults and rename requires Edit',
    (tester) async {
      final store = ProfileStore.defaults();
      store.selectLayout('Strato');
      store.profiles[store.selected].landscape['east']!.x = .3;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, (call) async => null);
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: ProfileEditor(
            profile: store.profiles[store.selected],
            store: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saved layouts'), findsOneWidget);
      expect(find.text('Duplicate'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();
      expect(store.profiles.length, 4);
      expect(store.profiles[store.selected].landscape['east']!.x, .81);
      await tester.tap(find.byTooltip('Edit layout name'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'My layout');
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      expect(store.profiles[store.selected].name, 'My layout');
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, null);
    },
  );

  testWidgets(
    'fullscreen editor changes toggle, opacity and enabled flags; saves a detached draft',
    (tester) async {
      final profile = ControllerProfile.preset('Strato');
      tester.view.physicalSize = const Size(1200, 700);
      tester.view.devicePixelRatio = 1;
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(
            key: key,
            child: LayoutEditorScreen(
              profile: profile,
              managesFullscreen: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Select All'), findsOneWidget);
      final toggle = tester.widget<ControlCheckbox>(
        find.widgetWithText(ControlCheckbox, 'Toggle Mode'),
      );
      toggle.onChanged!(true);
      await tester.pumpAndSettle();
      expect(profile.landscape['east']!.toggleMode, false);
      final enabled = tester.widget<ControlCheckbox>(
        find.widgetWithText(ControlCheckbox, 'Enabled'),
      );
      enabled.onChanged!(false);
      await tester.pumpAndSettle();
      enabled.onChanged!(true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('edit-l3')));
      await tester.pumpAndSettle();
      tester
          .widget<ControlCheckbox>(
            find.widgetWithText(ControlCheckbox, 'Enabled'),
          )
          .onChanged!(false);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final f = File('build/previews/editor-Strato.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  test(
    'late errors from a closed report pump do not pause a replacement session',
    () async {
      final pending = Completer<void>();
      var errors = 0;
      final pump = ReportPump((_) => pending.future, (_) => errors++);
      pump.add(ControllerInput.neutral(OutputMode.gamepad));
      pump.close();
      pending.completeError(StateError('old session'));
      await Future<void>.delayed(Duration.zero);
      expect(errors, 0);
    },
  );

  testWidgets(
    'Test controls opens the canvas editor and saves changes without live HID output',
    (tester) async {
      final store = ProfileStore.defaults();
      String? saved;
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, (call) async {
            calls.add(call.method);
            if (call.method == 'loadProfiles') return store.encode();
            if (call.method == 'saveProfiles')
              saved = (call.arguments as Map)['json'];
            if (call.method == 'getState')
              return {
                'status': 'connected',
                'session': 1,
                'deviceName': 'Test',
                'pairedDevices': [],
              };
            return null;
          });
      tester.view.physicalSize = const Size(1200, 700);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const ControllerApp());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Test controls'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test controls'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit layout'));
      await tester.pumpAndSettle();
      final scale = tester.widgetList<Slider>(find.byType(Slider)).first;
      scale.onChanged!(2);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save layout'));
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
      expect(
        ProfileStore.decode(saved!).profiles.first.landscape['east']!.scale,
        2,
      );
      expect(
        calls.where((c) => ['inputState', 'beginControls'].contains(c)),
        isEmpty,
      );
      expect(find.byType(LayoutEditorScreen), findsNothing);
      expect(find.byTooltip('Edit layout'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, null);
    },
  );
}
