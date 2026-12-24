import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/keyboard_deck.dart';
import 'package:device_controller/keyboard_model.dart';
import 'package:device_controller/main.dart';

void main() {
  late List<MethodCall> calls;
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk != null) {
      final file = File(
        '$sdk/engine/src/flutter/txt/third_party/fonts/Roboto-Regular.ttf',
      );
      await (FontLoader('Roboto')..addFont(
            Future.value(ByteData.sublistView(file.readAsBytesSync())),
          ))
          .load();
      await (FontLoader(
        'ControllerSymbols',
      )..addFont(rootBundle.load('assets/fonts/DejaVuSans.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, (call) async {
          calls.add(call);
          if (call.method == 'getState')
            return {'status': 'connected', 'session': 7, 'pairedDevices': []};
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, null),
  );
  Future<void> mount(
    WidgetTester tester, {
    Size size = const Size(700, 900),
    int session = 7,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RepaintBoundary(
            key: const ValueKey('debug-boundary'),
            child: SingleChildScrollView(
              child: KeyboardDeck(connected: true, session: session),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  }

  Finder key(String label) => find.byKey(ValueKey('key-$label'));
  Map frame() =>
      calls.lastWhere((c) => c.method == 'keyboardState').arguments as Map;
  List<int> bytes() => (frame()['bytes'] as Uint8List).toList();

  test('one owner cannot release another finger or physical key; rollover recovers', () {
    final held = KeyboardHeld();
    held.press('a', const KeyboardStroke(usage: 4, modifiers: 1));
    held.press('b', const KeyboardStroke(usage: 4, modifiers: 2));
    expect(held.packet.toList(), [3, 0, 4, 0, 0, 0, 0, 0]);
    held.release('a');
    expect(held.packet.toList(), [2, 0, 4, 0, 0, 0, 0, 0]);
    held.clear();
    for (var i = 4; i <= 10; i++) {
      held.press(i, KeyboardStroke(usage: i));
    }
    expect(held.packet.sublist(2), [1, 1, 1, 1, 1, 1]);
    held.release(10);
    expect(held.packet.sublist(2), [4, 5, 6, 7, 8, 9]);
    held.clear();
    expect(held.any, false);
    held.dispose();
  });
  testWidgets(
    'Ctrl Shift Alt and F4 hold independently with multiple pointers',
    (tester) async {
      await mount(tester);
      await tester.ensureVisible(find.text('Function keys'));
      await tester.tap(find.text('Function keys'));
      await tester.pumpAndSettle();
      final fingers = <TestGesture>[];
      for (final item in [(1, 'Ctrl'), (2, 'Shift'), (3, 'Alt'), (5, 'F4')]) {
        fingers.add(
          await tester.startGesture(
            tester.getCenter(key(item.$2)),
            pointer: item.$1,
          ),
        );
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(bytes(), [7, 0, 61, 0, 0, 0, 0, 0]);
      await fingers[2].up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), [3, 0, 61, 0, 0, 0, 0, 0]);
      await fingers[3].cancel();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), [3, 0, 0, 0, 0, 0, 0, 0]);
      for (final i in [0, 1]) {
        await fingers[i].up();
        await tester.pump(const Duration(milliseconds: 180));
      }
      expect(bytes(), List.filled(8, 0));
      expect(find.byType(FilterChip), findsNothing);
      expect(
        calls.where((c) => c.method == 'key' || c.method == 'getState'),
        isEmpty,
      );
      await close(tester);
    },
  );
  testWidgets(
    'arrows and action keys are simultaneous and do not refresh connection UI',
    (tester) async {
      await mount(tester);
      await tester.ensureVisible(key('↑'));
      await tester.pumpAndSettle();
      final up = await tester.startGesture(
        tester.getCenter(key('↑')),
        pointer: 1,
      );
      await tester.pump(const Duration(milliseconds: 180));
      final tab = await tester.startGesture(
        tester.getCenter(key('Tab')),
        pointer: 2,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes().sublist(2), [43, 82, 0, 0, 0, 0]);
      await tab.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes().sublist(2), [82, 0, 0, 0, 0, 0]);
      await up.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), List.filled(8, 0));
      expect(
        calls.where(
          (c) =>
              c.method == 'getState' ||
              c.method == 'key' ||
              c.method == 'start' ||
              c.method == 'stop',
        ),
        isEmpty,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await close(tester);
    },
  );
  testWidgets('all twelve function keys emit their own usages and release', (
    tester,
  ) async {
    await mount(tester);
    await tester.ensureVisible(find.text('Function keys'));
    await tester.tap(find.text('Function keys'));
    await tester.pumpAndSettle();
    for (var i = 1; i <= 12; i++) {
      await tester.ensureVisible(key('F$i'));
      await tester.pumpAndSettle();
      final finger = await tester.startGesture(tester.getCenter(key('F$i')));
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes()[2], 57 + i);
      await finger.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), List.filled(8, 0));
    }
    await close(tester);
  });
  testWidgets(
    'media bitmap permits simultaneous keys and preserves keyboard neutrality',
    (tester) async {
      await mount(tester);
      await tester.ensureVisible(find.text('Device controls'));
      await tester.tap(find.text('Device controls'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('Play / pause'));
      await tester.pumpAndSettle();
      final volume = await tester.startGesture(
        tester.getCenter(key('Volume +')),
        pointer: 1,
      );
      await tester.pump(const Duration(milliseconds: 180));
      final play = await tester.startGesture(
        tester.getCenter(key('Play / pause')),
        pointer: 2,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(frame()['consumer'], 20);
      expect(bytes(), List.filled(8, 0));
      await volume.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(frame()['consumer'], 16);
      await play.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(frame()['consumer'], 0);
      await close(tester);
    },
  );
  testWidgets(
    'scroll gestures starting on keys send no press, even during a fling',
    (tester) async {
      await mount(tester, size: const Size(432, 800));
      await tester.ensureVisible(find.text('Device controls'));
      await tester.tap(find.text('Device controls'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('Volume +'));
      await tester.pumpAndSettle();
      calls.clear();
      final finger = await tester.startGesture(
        tester.getCenter(key('Volume +')),
      );
      await tester.pump(const Duration(milliseconds: 35));
      await finger.moveBy(const Offset(0, 50));
      await tester.pump(const Duration(milliseconds: 35));
      await finger.moveBy(const Offset(0, 80));
      await finger.up();
      await tester.pumpAndSettle();
      expect(calls.where((c) => c.method == 'keyboardState'), isEmpty);
      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );

  testWidgets('a quick tap sends one ordered press and release', (
    tester,
  ) async {
    await mount(tester);
    await tester.ensureVisible(find.text('Device controls'));
    await tester.tap(find.text('Device controls'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('Calculator'));
    await tester.pumpAndSettle();
    calls.clear();
    await tester.tap(key('Calculator'));
    await tester.pump(const Duration(milliseconds: 45));
    await tester.pump(const Duration(milliseconds: 45));
    final frames = calls
        .where((c) => c.method == 'keyboardState')
        .map((c) => (c.arguments as Map)['consumer'])
        .toList();
    expect(frames, [512, 0]);
    await close(tester);
  });

  testWidgets(
    'the Dell key bank has F1 through F12, Print Screen and Calculator without extra panels',
    (tester) async {
      await mount(tester);
      expect(find.byType(SegmentedButton<KeyboardLayer>), findsOneWidget);
      expect(find.byType(ExpansionTile), findsNothing);
      for (var i = 1; i <= 12; i++) expect(key('F$i'), findsOneWidget);
      expect(key('Windows'), findsOneWidget);
      expect(key('Calculator'), findsNothing);
      expect(key('Print screen'), findsNothing);
      await tester.ensureVisible(find.text('Device controls'));
      await tester.tap(find.text('Device controls'));
      await tester.pumpAndSettle();
      final labels = tester
          .widgetList<HoldKey>(find.byType(HoldKey))
          .map((key) => key.label)
          .toList();
      expect(labels.sublist(labels.indexOf('Mute')), [
        'Mute',
        'Volume −',
        'Volume +',
        'Browser home',
        'Previous',
        'Play / pause',
        'Next',
        'Back',
        'Lock',
        'Recent apps',
        'Device home',
        'Search',
        'Print screen',
        'Calculator',
        'Brightness −',
        'Brightness +',
      ]);
      expect(key('Mail'), findsNothing);
      for (final label in [
        'Delete',
        'Space',
        'A',
        'C',
        'Task view',
        'Sound output',
        'Files',
      ]) {
        expect(key(label), findsNothing);
      }
      await close(tester);
    },
  );

  testWidgets('device controls share one uniform grid on phone and PC', (
    tester,
  ) async {
    const labels = [
      'Mute',
      'Volume −',
      'Volume +',
      'Browser home',
      'Previous',
      'Play / pause',
      'Next',
      'Back',
      'Lock',
      'Recent apps',
      'Device home',
      'Search',
      'Print screen',
      'Calculator',
      'Brightness −',
      'Brightness +',
    ];
    for (final width in [360.0, 432.0, 1000.0]) {
      await mount(tester, size: Size(width, 1600));
      await tester.tap(find.text('Device controls'));
      await tester.pumpAndSettle();
      final first = tester.getRect(key(labels.first));
      for (var i = 0; i < labels.length; i++) {
        final rect = tester.getRect(key(labels[i]));
        expect(rect.width, closeTo(first.width, 0.01), reason: labels[i]);
        expect(rect.height, first.height, reason: labels[i]);
        expect(
          rect.left,
          closeTo(first.left + (i % 3) * (first.width + 8), 0.01),
        );
        expect(
          rect.top,
          closeTo(first.top + (i ~/ 3) * (first.height + 8), 0.01),
        );
      }
      expect(tester.takeException(), isNull);
      await close(tester);
    }
  });

  testWidgets(
    'brightness controls send high consumer bits and release cleanly',
    (tester) async {
      await mount(tester);
      await tester.tap(find.text('Device controls'));
      await tester.pumpAndSettle();
      for (final item in [('Brightness −', 8192), ('Brightness +', 16384)]) {
        await tester.ensureVisible(key(item.$1));
        await tester.pumpAndSettle();
        final finger = await tester.startGesture(
          tester.getCenter(key(item.$1)),
        );
        await tester.pump(const Duration(milliseconds: 180));
        expect(frame()['consumer'], item.$2);
        expect(bytes(), List.filled(8, 0));
        await finger.up();
        await tester.pump(const Duration(milliseconds: 180));
        expect(frame()['consumer'], 0);
      }
      await close(tester);
    },
  );

  testWidgets('Print Screen sends usage 70 inside Device controls', (
    tester,
  ) async {
    await mount(tester);
    for (final bank in ['Device controls']) {
      await tester.ensureVisible(find.text(bank));
      await tester.tap(find.text(bank));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('Print screen'));
      await tester.pumpAndSettle();
      calls.clear();
      await tester.tap(key('Print screen'));
      await tester.pump(const Duration(milliseconds: 60));
      final states = calls
          .where((c) => c.method == 'keyboardState')
          .map((c) => (c.arguments as Map)['bytes'] as Uint8List)
          .toList();
      expect(states.first.toList(), [0, 0, 70, 0, 0, 0, 0, 0]);
      expect(states.last.toList(), List.filled(8, 0));
    }
    await close(tester);
  });

  testWidgets('Windows modifier and the device navigation actions reach HID', (
    tester,
  ) async {
    await mount(tester);
    await tester.ensureVisible(key('Windows'));
    await tester.pumpAndSettle();
    final win = await tester.startGesture(tester.getCenter(key('Windows')));
    await tester.pump(const Duration(milliseconds: 180));
    expect(bytes()[0], 8);
    await win.up();
    await tester.pump();
    expect(bytes()[0], 0);
    await tester.ensureVisible(find.text('Device controls'));
    await tester.tap(find.text('Device controls'));
    await tester.pumpAndSettle();
    for (final action in [('Browser home', 256)]) {
      await tester.ensureVisible(key(action.$1));
      await tester.pumpAndSettle();
      calls.clear();
      await tester.tap(key(action.$1));
      await tester.pump(const Duration(milliseconds: 60));
      final masks = calls
          .where((c) => c.method == 'keyboardState')
          .map((c) => (c.arguments as Map)['consumer'])
          .toList();
      expect(masks, [action.$2, 0]);
    }
    await close(tester);
  });

  testWidgets(
    'Lock and device Home send distinct system chords, separate from browser Home',
    (tester) async {
      await mount(tester);
      await tester.ensureVisible(find.text('Device controls'));
      await tester.tap(find.text('Device controls'));
      await tester.pumpAndSettle();
      for (final item in [
        ('Lock', 15),
        ('Device home', 7),
        ('Recent apps', 43),
      ]) {
        await tester.ensureVisible(key(item.$1));
        await tester.pumpAndSettle();
        calls.clear();
        await tester.tap(key(item.$1));
        await tester.pump(const Duration(milliseconds: 60));
        final states = calls
            .where((c) => c.method == 'keyboardState')
            .map((c) => c.arguments as Map)
            .toList();
        expect((states.first['bytes'] as Uint8List).toList(), [
          8,
          0,
          item.$2,
          0,
          0,
          0,
          0,
          0,
        ]);
        expect(states.first['consumer'], 0);
        expect((states.last['bytes'] as Uint8List).toList(), List.filled(8, 0));
      }
      expect(find.byType(SegmentedButton<bool>), findsNothing);
      expect(find.text('Receiving PC'), findsNothing);
      expect(find.text('Receiving phone'), findsNothing);
      await close(tester);
    },
  );

  testWidgets(
    'disarming cancels a pending key before it can emit a late press',
    (tester) async {
      await mount(tester);
      await tester.ensureVisible(key('Ctrl'));
      await tester.pumpAndSettle();
      calls.clear();
      final finger = await tester.startGesture(tester.getCenter(key('Ctrl')));
      await tester.pump(const Duration(milliseconds: 25));
      tester.state<KeyboardDeckState>(find.byType(KeyboardDeck)).releaseAll();
      await tester.pump(const Duration(milliseconds: 250));
      await finger.up();
      await tester.pump(const Duration(milliseconds: 100));
      expect(calls.where((c) => c.method == 'keyboardState'), isEmpty);
      await close(tester);
    },
  );

  testWidgets(
    'typing keeps focus, held Shift and scroll position when action keys are pressed',
    (tester) async {
      await mount(tester);
      await tester.ensureVisible(find.text('Use PC keyboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use PC keyboard'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      final focus = field.focusNode;
      final position = tester.getTopLeft(find.byType(TextField));
      await tester.ensureVisible(key('Shift'));
      await tester.pumpAndSettle();
      final shift = await tester.startGesture(
        tester.getCenter(key('Shift')),
        pointer: 1,
      );
      await tester.pump(const Duration(milliseconds: 180));
      await tester.enterText(find.byType(TextField), 'a');
      await tester.pump(const Duration(milliseconds: 180));
      expect(calls.lastWhere((c) => c.method == 'edit').arguments, {
        'deletes': 0,
        'text': 'a',
        'modifiers': 2,
        'session': 7,
      });
      final left = await tester.startGesture(
        tester.getCenter(key('←')),
        pointer: 2,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes()[0], 2);
      expect(bytes()[2], 80);
      await left.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), [2, 0, 0, 0, 0, 0, 0, 0]);
      expect(
        identical(
          tester.widget<TextField>(find.byType(TextField)).focusNode,
          focus,
        ),
        true,
      );
      expect(focus!.hasFocus, true);
      expect(tester.getTopLeft(find.byType(TextField)), position);
      await shift.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), List.filled(8, 0));
      expect(calls.where((c) => c.method == 'getState'), isEmpty);
      await close(tester);
    },
  );
  testWidgets(
    'captured physical Ctrl Alt Delete forwards held state and key-up',
    (tester) async {
      await mount(tester);
      tester
          .state<KeyboardDeckState>(find.byType(KeyboardDeck))
          .startTyping(physical: true);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.controlLeft,
        physicalKey: PhysicalKeyboardKey.controlLeft,
      );
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.altLeft,
        physicalKey: PhysicalKeyboardKey.altLeft,
      );
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.delete,
        physicalKey: PhysicalKeyboardKey.delete,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), [5, 0, 76, 0, 0, 0, 0, 0]);
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.controlLeft,
        physicalKey: PhysicalKeyboardKey.controlLeft,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes()[0], 4);
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.delete,
        physicalKey: PhysicalKeyboardKey.delete,
      );
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.altLeft,
        physicalKey: PhysicalKeyboardKey.altLeft,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), List.filled(8, 0));
      await close(tester);
    },
  );
  testWidgets(
    'physical modifier and mouse-operated function key combine on the PC workspace',
    (tester) async {
      await mount(tester);
      tester
          .state<KeyboardDeckState>(find.byType(KeyboardDeck))
          .startTyping(physical: true);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.controlLeft,
        physicalKey: PhysicalKeyboardKey.controlLeft,
      );
      await tester.pump(const Duration(milliseconds: 180));
      await tester.ensureVisible(find.text('Function keys'));
      await tester.tap(find.text('Function keys'));
      await tester.pumpAndSettle();
      final pointer = await tester.startGesture(
        tester.getCenter(key('F4')),
        pointer: 1,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), [1, 0, 61, 0, 0, 0, 0, 0]);
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.controlLeft,
        physicalKey: PhysicalKeyboardKey.controlLeft,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), [0, 0, 61, 0, 0, 0, 0, 0]);
      await pointer.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), List.filled(8, 0));
      await close(tester);
    },
  );

  testWidgets(
    'compact keyboard survives portrait landscape and IME constraints',
    (tester) async {
      for (final size in [
        const Size(360, 780),
        const Size(760, 360),
        const Size(360, 240),
      ]) {
        await mount(tester, size: size);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Use PC keyboard'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Use PC keyboard'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await close(tester);
      }
    },
  );
  testWidgets(
    'parent polling and tab switching keep the deck stable then cancel held input',
    (tester) async {
      tester.view.physicalSize = const Size(432, 936);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const ControllerApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keyboard'));
      await tester.pumpAndSettle();
      final deck = tester.state(find.byType(KeyboardDeck));
      await tester.ensureVisible(find.text('Use PC keyboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use PC keyboard'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('↑'));
      await tester.pumpAndSettle();
      final up = await tester.startGesture(
        tester.getCenter(key('↑')),
        pointer: 1,
      );
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pump(const Duration(seconds: 1));
      expect(identical(deck, tester.state(find.byType(KeyboardDeck))), true);
      expect(bytes()[2], 82);
      final before = calls.where((c) => c.method == 'keyboardRelease').length;
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gamepad'), pointer: 20);
      await tester.pumpAndSettle();
      expect(
        calls.where((c) => c.method == 'keyboardRelease').length,
        greaterThan(before),
      );
      await up.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byType(KeyboardDeck), findsNothing);
      await close(tester);
    },
  );
  testWidgets(
    'IME resize and landscape preserve the typing field and modifier owners',
    (tester) async {
      tester.view.physicalSize = const Size(432, 936);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const ControllerApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keyboard'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Use PC keyboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use PC keyboard'));
      await tester.pumpAndSettle();
      final focus = tester.widget<TextField>(find.byType(TextField)).focusNode;
      await tester.ensureVisible(key('Shift'));
      await tester.pumpAndSettle();
      final shift = await tester.startGesture(
        tester.getCenter(key('Shift')),
        pointer: 1,
      );
      await tester.pump(const Duration(milliseconds: 180));
      expect(focus!.hasFocus, true, reason: 'before changing IME insets');
      tester.view.viewInsets = const FakeViewPadding(bottom: 360);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(focus.hasFocus, true);
      expect(
        identical(
          tester.widget<TextField>(find.byType(TextField)).focusNode,
          focus,
        ),
        true,
      );
      expect(bytes()[0], 2);
      tester.view.viewInsets = const FakeViewPadding();
      tester.view.physicalSize = const Size(760, 360);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(focus.hasFocus, true);
      await shift.up();
      await tester.pump(const Duration(milliseconds: 180));
      expect(bytes(), List.filled(8, 0));
      await close(tester);
      tester.view.resetViewInsets();
    },
  );

  testWidgets(
    'restored main page keeps tabs below the connection card and no top diagnostics',
    (tester) async {
      tester.view.physicalSize = const Size(432, 936);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(const ControllerApp());
      await tester.pumpAndSettle();
      final appbar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appbar.bottom, isNull);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Copy diagnostics'),
        ),
        findsNothing,
      );
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('input-tabs'))).dy,
        greaterThan(tester.getBottomLeft(find.text('Stop controller')).dy),
      );
      await tester.tap(find.text('Keyboard'));
      await tester.pumpAndSettle();
      expect(find.byType(SegmentedButton<int>), findsNothing);
      await tester.ensureVisible(find.text('Typing test'));
      await tester.pumpAndSettle();
      final card = tester.widget<Card>(
        find
            .ancestor(of: find.text('Typing test'), matching: find.byType(Card))
            .first,
      );
      expect(
        card.color ??
            Theme.of(tester.element(find.text('Typing test'))).cardTheme.color,
        Colors.white,
      );
      expect(
        Theme.of(tester.element(find.text('Typing test'))).brightness,
        Brightness.light,
      );
      await tester.ensureVisible(find.text('Device controls'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gamepad'));
      await tester.pumpAndSettle();
      expect(find.byType(ControllerPanel), findsOneWidget);
      await close(tester);
    },
  );

  testWidgets('render the restored typing card in the existing app', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(432, 936);
    tester.view.devicePixelRatio = 1;
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: boundary, child: const ControllerApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keyboard'));
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(
      tester.element(find.text('Typing test')),
      alignment: 0,
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final img =
          await (boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      final file = File('build/previews/restored-keyboard.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(data!.buffer.asUint8List());
      img.dispose();
    });
    await close(tester);
  });

  testWidgets('capture device controls layout', (tester) async {
    for (final item in [
      ('phone', const Size(432, 1600)),
      ('pc', const Size(1000, 1100)),
    ]) {
      await mount(tester, size: item.$2);
      await tester.tap(find.text('Device controls'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('debug-boundary')),
        );
        final img = await boundary.toImage(pixelRatio: 1);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/previews/device-controls-${item.$1}.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(data!.buffer.asUint8List());
        img.dispose();
      });
      await close(tester);
    }
  });
}
