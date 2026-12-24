import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/main.dart';
import 'package:device_controller/controller_model.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/pc_gamepad.dart';
import 'package:device_controller/pc_gamepad_model.dart';
import 'package:device_controller/pc_gamepad_session.dart';

void main() {
  late List<MethodCall> calls;
  var data = '', legacy = '', status = 'connected';
  var session = 10;
  setUp(() {
    calls = [];
    data = '';
    legacy = '';
    status = 'connected';
    session = 10;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, (c) async {
          calls.add(c);
          switch (c.method) {
            case 'loadPcGamepadProfiles':
              return data;
            case 'loadProfiles':
              return legacy;
            case 'savePcGamepadProfiles':
              data = c.arguments['json'] as String;
              return null;
            case 'beginControls':
              session++;
              return null;
            case 'endControls':
              session++;
              return null;
            case 'getState':
              return {
                'status': status,
                'session': session,
                'deviceName': 'PC',
                'pairedDevices': [],
              };
          }
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, null),
  );
  Future<void> mount(WidgetTester t, {double width = 1100}) async {
    t.view.physicalSize = Size(width, 1800);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PcGamepadPanel(
              connected: true,
              selected: true,
              onEnter: () {},
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump();
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  }

  Finder key(String a) => find.byKey(ValueKey('map-$a'));
  Future<void> tapKey(WidgetTester t, String a) async {
    await t.ensureVisible(key(a));
    await t.tap(key(a));
    await t.pumpAndSettle();
  }

  Future<void> press(
    WidgetTester t,
    LogicalKeyboardKey k,
    PhysicalKeyboardKey p, {
    bool down = true,
  }) async {
    if (down) {
      await t.sendKeyDownEvent(k, physicalKey: p);
    } else {
      await t.sendKeyUpEvent(k, physicalKey: p);
    }
    await t.pump(const Duration(milliseconds: 20));
  }

  List<int> packet() =>
      (calls.lastWhere((c) => c.method == 'inputState').arguments['bytes']
              as Uint8List)
          .toList();
  test('desktop profiles round trip without controller or layout fields', () {
    final s = PcGamepadStore.defaults();
    expect(s.profiles, hasLength(1));
    s.profiles.add(PcGamepadProfile(name: 'Racing'));
    s.selectedId = s.profiles.last.id;
    s.selected.bindings['south'] = 4;
    final d = PcGamepadStore.decode(s.encode());
    expect(d.selected.name, 'Racing');
    expect(d.selected.bindings['south'], 4);
    expect(d.profiles.first.bindings['south'], 27);
    final j = jsonDecode(s.encode()) as Map;
    expect(j.keys, unorderedEquals(['schema', 'kind', 'selected', 'profiles']));
    expect(j['profiles'][0].keys, unorderedEquals(['id', 'name', 'bindings']));
    j['profiles'][0]['bindings']['south'] = 9999;
    expect(() => PcGamepadStore.decode(jsonEncode(j)), throwsFormatException);
  });
  test(
    'legacy defaults collapse and custom profiles preserve their mappings',
    () {
      final old = ProfileStore.defaults();
      expect(PcGamepadStore.fromLegacy(old.encode()).profiles, hasLength(1));
      old.selectLayout('Strato');
      old.createProfile('Racing');
      old.activeProfile.settings.pcBindings['south'] = 4;
      final before = old.encode(), p = PcGamepadStore.fromLegacy(before);
      expect(p.profiles, hasLength(2));
      expect(p.selected.name, 'Racing');
      expect(p.selected.bindings['south'], 4);
      expect(old.encode(), before);
    },
  );
  test('Eden key defaults and independent half-deflection stick modifier', () {
    final p = PcGamepadProfile(name: 'Default');
    expect(p.bindings['east'], 6);
    expect(p.bindings['home'], 0);
    final i = PcKeyboardGamepadInput(p);
    i.key(26, true);
    i.key(15, true);
    i.key(27, true);
    i.key(79, true);
    ByteData b() => ByteData.sublistView(i.packet());
    expect(b().getInt16(5, Endian.little), -32767);
    expect(b().getInt16(7, Endian.little), 32767);
    expect(i.packet()[0] & 1, 1);
    expect(i.packet()[2], 2);
    i.key(225, true);
    expect(b().getInt16(5, Endian.little), -16384);
    expect(b().getInt16(7, Endian.little), 32767);
    i.key(225, false);
    expect(b().getInt16(5, Endian.little), -32767);
    i.key(22, true);
    expect(b().getInt16(5, Endian.little), 0);
    i.dispose();
  });
  testWidgets(
    'Windows exposes only desktop profiles and keyboard gamepad mappings',
    (t) async {
      t.view.physicalSize = const Size(1200, 1800);
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(const ControllerApp());
      await t.pumpAndSettle();
      expect(find.byType(PcGamepadPanel), findsOneWidget);
      expect(find.text('Test controls'), findsOneWidget);
      expect(find.byType(ControllerPanel), findsNothing);
      expect(find.byType(ControllerCanvas), findsNothing);
      for (final s in [
        'Open controller',
        'Layout & mappings',
        'Strato',
        'Citra',
      ]) {
        expect(find.text(s), findsNothing);
      }
      expect(PcGamepadStore.decode(data).profiles, hasLength(1));
      expect(calls.where((c) => c.method == 'saveProfiles'), isEmpty);
      await close(t);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'create profile, capture key and explicitly save independent mappings',
    (t) async {
      await mount(t);
      await t.tap(find.text('New profile'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Racing');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      await tapKey(t, 'south');
      await press(t, LogicalKeyboardKey.keyZ, PhysicalKeyboardKey.keyZ);
      await press(
        t,
        LogicalKeyboardKey.keyZ,
        PhysicalKeyboardKey.keyZ,
        down: false,
      );
      expect(PcGamepadStore.decode(data).selected.bindings['south'], 27);
      await t.ensureVisible(find.text('Save profile'));
      await t.tap(find.text('Save profile'));
      await t.pumpAndSettle();
      final saved = PcGamepadStore.decode(data);
      expect(saved.selected.name, 'Racing');
      expect(saved.selected.bindings['south'], 29);
      expect(saved.profiles.first.bindings['south'], 27);
      await close(t);
      await mount(t);
      expect(
        find.descendant(of: key('south'), matching: find.text('Z')),
        findsOneWidget,
      );
      await close(t);
    },
  );
  testWidgets(
    'capture cancels on Escape and timeout; context menu clears binding',
    (t) async {
      await mount(t);
      await tapKey(t, 'south');
      expect(find.text('[waiting]'), findsOneWidget);
      await press(t, LogicalKeyboardKey.escape, PhysicalKeyboardKey.escape);
      await press(
        t,
        LogicalKeyboardKey.escape,
        PhysicalKeyboardKey.escape,
        down: false,
      );
      expect(
        find.descendant(of: key('south'), matching: find.text('X')),
        findsOneWidget,
      );
      await tapKey(t, 'south');
      await t.pump(const Duration(milliseconds: 4100));
      expect(find.textContaining('Mapping timed out'), findsOneWidget);
      await t.tap(key('south'), buttons: 2);
      await t.pumpAndSettle();
      await t.tap(find.text('Clear'));
      await t.pumpAndSettle();
      expect(
        find.descendant(of: key('south'), matching: find.text('Unassigned')),
        findsOneWidget,
      );
      expect(PcGamepadStore.decode(data).selected.bindings['south'], 27);
      await t.ensureVisible(find.text('Save profile'));
      await t.tap(find.text('Save profile'));
      await t.pumpAndSettle();
      expect(PcGamepadStore.decode(data).selected.bindings['south'], 0);
      await close(t);
    },
  );
  testWidgets(
    'unsaved mapping changes can be cancelled or discarded on profile switch',
    (t) async {
      final p = PcGamepadStore.defaults();
      p.profiles.add(PcGamepadProfile(name: 'Racing'));
      data = p.encode();
      await mount(t);
      await tapKey(t, 'south');
      await press(t, LogicalKeyboardKey.keyV, PhysicalKeyboardKey.keyV);
      await press(
        t,
        LogicalKeyboardKey.keyV,
        PhysicalKeyboardKey.keyV,
        down: false,
      );
      Future<void> choose() async {
        await t.ensureVisible(find.byType(DropdownButtonFormField<String>));
        await t.tap(find.byType(DropdownButtonFormField<String>));
        await t.pumpAndSettle();
        await t.tap(find.text('Racing').last);
        await t.pumpAndSettle();
      }

      await choose();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(PcGamepadStore.decode(data).selected.name, 'Default');
      expect(find.text('Unsaved mappings'), findsOneWidget);
      await choose();
      await t.tap(find.text('Discard'));
      await t.pumpAndSettle();
      expect(PcGamepadStore.decode(data).selected.name, 'Racing');
      expect(PcGamepadStore.decode(data).profiles.first.bindings['south'], 27);
      await close(t);
    },
  );
  testWidgets(
    'PC tab switches keep page bounds stable and disarm gamepad input',
    (t) async {
      t.view.physicalSize = const Size(1200, 1800);
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(const ControllerApp());
      await t.pumpAndSettle();
      final gamepadPage = t.getRect(find.byType(ListView).first);
      await t.ensureVisible(find.text('Start gamepad'));
      await t.tap(find.text('Start gamepad'));
      await t.pumpAndSettle();
      await press(t, LogicalKeyboardKey.keyX, PhysicalKeyboardKey.keyX);
      t
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await t.pumpAndSettle();
      await t.tap(find.text('Keyboard'));
      await t.pumpAndSettle();
      expect(t.getRect(find.byType(ListView).first), gamepadPage);
      await press(
        t,
        LogicalKeyboardKey.keyX,
        PhysicalKeyboardKey.keyX,
        down: false,
      );
      final n = calls.where((c) => c.method == 'inputState').length;
      await t.pump(const Duration(seconds: 1));
      expect(calls.where((c) => c.method == 'inputState').length, n);
      expect(calls.any((c) => c.method == 'endControls'), isTrue);
      expect(find.text('Typing test'), findsOneWidget);
      await t.tap(
        find.descendant(
          of: find.byKey(const ValueKey('input-tabs')),
          matching: find.text('Gamepad'),
        ),
      );
      await t.pumpAndSettle();
      expect(t.getRect(find.byType(ListView).first), gamepadPage);
      for (final width in [700.0, 1600.0]) {
        t.view.physicalSize = Size(width, 1800);
        await t.pumpAndSettle();
        final resized = t.getRect(find.byType(ListView).first);
        await t.ensureVisible(find.byKey(const ValueKey('input-tabs')));
        await t.tap(
          find.descendant(
            of: find.byKey(const ValueKey('input-tabs')),
            matching: find.text('Keyboard'),
          ),
        );
        await t.pumpAndSettle();
        expect(t.getRect(find.byType(ListView).first), resized);
        await t.tap(
          find.descendant(
            of: find.byKey(const ValueKey('input-tabs')),
            matching: find.text('Gamepad'),
          ),
        );
        await t.pumpAndSettle();
        expect(t.getRect(find.byType(ListView).first), resized);
        expect(t.takeException(), isNull);
      }
      await close(t);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'physical keyboard controls gamepad buttons and both sticks with neutral release',
    (t) async {
      await mount(t);
      await t.tap(find.text('Start gamepad'));
      await t.pumpAndSettle();
      expect(calls.lastWhere((c) => c.method == 'beginControls').arguments, {
        'mode': 'gamepad',
      });
      await press(t, LogicalKeyboardKey.keyX, PhysicalKeyboardKey.keyX);
      await press(t, LogicalKeyboardKey.keyW, PhysicalKeyboardKey.keyW);
      await press(t, LogicalKeyboardKey.keyL, PhysicalKeyboardKey.keyL);
      final p = packet(), b = ByteData.sublistView(Uint8List.fromList(p));
      expect(p.length, 13);
      expect(p[0] & 1, 1);
      expect(b.getInt16(5, Endian.little), -32767);
      expect(b.getInt16(7, Endian.little), 32767);
      for (final k in [
        (LogicalKeyboardKey.keyX, PhysicalKeyboardKey.keyX),
        (LogicalKeyboardKey.keyW, PhysicalKeyboardKey.keyW),
        (LogicalKeyboardKey.keyL, PhysicalKeyboardKey.keyL),
      ]) {
        await press(t, k.$1, k.$2, down: false);
      }
      expect(packet(), ControllerInput.neutral(OutputMode.gamepad).toList());
      await t.tap(find.text('Stop gamepad'));
      await t.pumpAndSettle();
      final n = calls.where((c) => c.method == 'inputState').length;
      await t.pump(const Duration(seconds: 1));
      expect(calls.where((c) => c.method == 'inputState').length, n);
      expect(
        calls.where(
          (c) =>
              c.method == 'stop' ||
              c.method == 'setControllerFullscreen' ||
              c.method == 'keyboardState',
        ),
        isEmpty,
      );
      await close(t);
    },
  );
  testWidgets('focus loss and a changed receiver session stop captured input', (
    t,
  ) async {
    await mount(t);
    await t.tap(find.text('Start gamepad'));
    await t.pumpAndSettle();
    await press(t, LogicalKeyboardKey.keyX, PhysicalKeyboardKey.keyX);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pumpAndSettle();
    expect(find.text('Keyboard input stopped'), findsOneWidget);
    await press(
      t,
      LogicalKeyboardKey.keyX,
      PhysicalKeyboardKey.keyX,
      down: false,
    );
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    await t.tap(find.text('Start gamepad'));
    await t.pumpAndSettle();
    session++;
    await t.pump(const Duration(milliseconds: 550));
    await t.pump();
    expect(
      find.textContaining('Receiver changed or disconnected'),
      findsOneWidget,
    );
    await close(t);
  });
  testWidgets('a late Begin cannot re-arm controls after Stop', (t) async {
    final begin = Completer<dynamic>(), events = <String>[];
    final s = PcGamepadSession((m, a) async {
      events.add(m);
      if (m == 'beginControls') return begin.future;
      if (m == 'getState') return {'status': 'connected', 'session': 7};
      return null;
    });
    final start = s.start(PcGamepadProfile(name: 'Test'));
    await t.pump();
    final end = s.stop();
    begin.complete();
    await start;
    await end;
    expect(events.last, 'endControls');
    expect(s.active, isFalse);
    expect(s.busy, isFalse);
    s.dispose();
    await t.pump();
  });
  testWidgets('invalid profile data is not overwritten with defaults', (
    t,
  ) async {
    data = '{broken';
    await mount(t);
    expect(find.text('Retry loading profiles'), findsOneWidget);
    expect(calls.where((c) => c.method == 'savePcGamepadProfiles'), isEmpty);
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start gamepad'),
          )
          .onPressed,
      isNull,
    );
    await close(t);
  });
  testWidgets('desktop profile mappings render at desktop and narrow widths', (
    t,
  ) async {
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk != null) {
      await (FontLoader('Roboto')..addFont(
            Future.value(
              ByteData.sublistView(
                File(
                  '$sdk/engine/src/flutter/txt/third_party/fonts/Roboto-Regular.ttf',
                ).readAsBytesSync(),
              ),
            ),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
    await t.pumpWidget(const ControllerApp());
    await t.pumpAndSettle();
    final theme = t.widget<MaterialApp>(find.byType(MaterialApp)).theme;
    for (final w in [420.0, 1000.0]) {
      t.view.physicalSize = Size(w, 1800);
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: RepaintBoundary(
              key: const ValueKey('pc-render'),
              child: SingleChildScrollView(
                child: PcGamepadPanel(
                  connected: true,
                  selected: true,
                  onEnter: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      if (w == 1000) {
        await t.runAsync(() async {
          final image = await t
              .renderObject<RenderRepaintBoundary>(
                find.byKey(const ValueKey('pc-render')),
              )
              .toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final f = File('build/previews/pc-gamepad-profiles.png');
          await f.parent.create(recursive: true);
          await f.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await close(t);
    }
  });
}
