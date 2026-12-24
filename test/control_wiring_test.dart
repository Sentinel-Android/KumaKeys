import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/controller_model.dart';
import 'package:device_controller/layout_modes.dart';

// Independent expected HID usage contract (including the generic C/Z gaps).
const expectedBits = {
  'south': 0,
  'east': 1,
  'west': 3,
  'north': 4,
  'l1': 6,
  'r1': 7,
  'l2': 8,
  'r2': 9,
  'select': 10,
  'start': 11,
  'home': 12,
  'l3': 13,
  'r3': 14,
  'capture': 15,
};
const cardinalHat = {'up': 0, 'right': 2, 'down': 4, 'left': 6};

void main() {
  for (final style in layoutModes) {
    for (final mode in OutputMode.values) {
      testWidgets(
        '$style ${mode.name}: every canvas control and saved PC mapping reaches the native bridge',
        (tester) async {
          final calls = <MethodCall>[];
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(controllerChannel, (call) async {
                calls.add(call);
                if (call.method == 'getState')
                  return {'status': 'connected', 'session': 1};
                return null;
              });
          final original = ControllerProfile.preset(style)
            ..mode = mode
            ..portraitConfigured = true;
          original.leftStick = StickSettings(deadZone: 0);
          original.rightStick = StickSettings(deadZone: 0);
          for (var i = 0; i < allActions.length; i++) {
            original.bindings[allActions[i]] = KeyBinding(
              30 + i,
              i.isEven ? 1 : 2,
            );
            original.pcBindings[allActions[i]] = 4 + i;
          }
          // Exercise saved-profile decoding rather than an in-memory-only mapping.
          final profile = ControllerProfile.fromJson(original.toJson());
          for (final layout in [profile.portrait, profile.landscape]) {
            for (final placement in layout.values) {
              placement.visible = true;
            }
          }
          Uint8List packet() {
            final data =
                calls.lastWhere((c) => c.method == 'inputState').arguments
                    as Map;
            expect(data['reportId'], mode == OutputMode.keyboard ? 1 : 2);
            expect(data['session'], 1);
            return data['bytes'] as Uint8List;
          }

          void expectNeutral() =>
              expect(packet(), ControllerInput.neutral(mode));
          void expectAction(String id, {bool pc = false}) {
            final p = packet();
            if (mode == OutputMode.keyboard) {
              final binding = profile.bindings[id]!;
              expect(
                p[0],
                pc ? 0 : binding.modifiers,
                reason: '$style $id modifiers',
              );
              expect(
                p.sublist(2),
                contains(pc ? profile.pcBindings[id] : binding.usage),
                reason: '$style $id key',
              );
            } else {
              final data = ByteData.sublistView(p);
              expect(
                data.getUint16(0, Endian.little),
                expectedBits.containsKey(id) ? 1 << expectedBits[id]! : 0,
                reason: '$style $id buttons',
              );
              expect(p[2], cardinalHat[id] ?? 8, reason: '$style $id hat');
              final axis = switch (id) {
                'leftLeft' => (3, -32767),
                'leftRight' => (3, 32767),
                'leftUp' => (5, -32767),
                'leftDown' => (5, 32767),
                'rightLeft' => (7, -32767),
                'rightRight' => (7, 32767),
                'rightUp' => (9, -32767),
                'rightDown' => (9, 32767),
                _ => null,
              };
              for (final offset in [3, 5, 7, 9]) {
                expect(
                  data.getInt16(offset, Endian.little),
                  axis?.$1 == offset ? axis!.$2 : 0,
                  reason: '$style $id axis $offset',
                );
              }
              expect(p[11], id == 'l2' ? 255 : 0);
              expect(p[12], id == 'r2' ? 255 : 0);
            }
          }

          for (final size in [const Size(1536, 704), const Size(704, 1536)]) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1;
            await tester.pumpWidget(
              MaterialApp(
                home: ControllerPlayScreen(profile: profile, session: 1),
              ),
            );
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 700));
            for (final id
                in modePositions(style, size.width > size.height).keys.where(
                  (id) =>
                      !['menu', 'dpad', 'leftStick', 'rightStick'].contains(id),
                )) {
              final widget = tester.widget<TouchButton>(
                find.descendant(
                  of: find.byKey(ValueKey('control-$id')),
                  matching: find.byType(TouchButton),
                ),
              );
              widget.onChanged(true);
              await tester.pump();
              expectAction(id);
              widget.onChanged(false);
              await tester.pump();
              expectNeutral();
            }
            final dpad = find.byType(TouchDpad);
            if (dpad.evaluate().isNotEmpty) {
              final widget = tester.widget<TouchDpad>(dpad);
              for (final item in [
                (0, -1, 'up'),
                (1, 0, 'right'),
                (0, 1, 'down'),
                (-1, 0, 'left'),
              ]) {
                widget.onChanged(item.$1, item.$2);
                await tester.pump();
                expectAction(item.$3);
                widget.onChanged(0, 0);
                await tester.pump();
                expectNeutral();
              }
              widget.onChanged(1, -1);
              await tester.pump();
              if (mode == OutputMode.gamepad) {
                expect(packet()[2], 1);
              } else {
                expect(
                  packet().sublist(2),
                  containsAll([
                    profile.bindings['up']!.usage,
                    profile.bindings['right']!.usage,
                  ]),
                );
              }
              widget.onChanged(0, 0);
              await tester.pump();
            }
            for (final id in ['leftStick', 'rightStick']) {
              final finder = find.descendant(
                of: find.byKey(ValueKey('control-$id')),
                matching: find.byType(TouchStick),
              );
              if (finder.evaluate().isEmpty) continue;
              final widget = tester.widget<TouchStick>(finder);
              final prefix = id == 'leftStick' ? 'left' : 'right';
              for (final item in [
                (1.0, 0.0, 'Right'),
                (-1.0, 0.0, 'Left'),
                (0.0, -1.0, 'Up'),
                (0.0, 1.0, 'Down'),
              ]) {
                widget.onChanged(item.$1, item.$2);
                await tester.pump();
                expectAction('$prefix${item.$3}');
                widget.onChanged(0, 0);
                await tester.pump();
                expectNeutral();
              }
              if (widget.onClickChanged != null) {
                widget.onClickChanged!(true);
                await tester.pump();
                expectAction(id == 'leftStick' ? 'l3' : 'r3');
                widget.onClickChanged!(false);
                await tester.pump();
                expectNeutral();
              }
            }
            // Physical key events go through the real Focus handler and ReportPump.
            for (final id in allActions) {
              final physical = PhysicalKeyboardKey(
                0x70000 | profile.pcBindings[id]!,
              );
              await tester.sendKeyDownEvent(
                LogicalKeyboardKey.keyA,
                physicalKey: physical,
              );
              await tester.pump();
              expectAction(id, pc: true);
              await tester.sendKeyUpEvent(
                LogicalKeyboardKey.keyA,
                physicalKey: physical,
              );
              await tester.pump();
              expectNeutral();
            }
            if (style == 'Strato') {
              final menu = tester.widget<TouchButton>(
                find.descendant(
                  of: find.byKey(const ValueKey('control-menu')),
                  matching: find.byType(TouchButton),
                ),
              );
              menu.onChanged(true);
              await tester.pump();
              expect(find.text('Resume'), findsOneWidget);
              expect(calls.where((c) => c.method == 'endControls'), isNotEmpty);
            }
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox());
          }
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(controllerChannel, null);
        },
      );
    }
  }
}
