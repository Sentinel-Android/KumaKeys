import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/controller_model.dart';
import 'package:device_controller/eden_controls.dart';

void main() {
  testWidgets(
    'stock bounds match Eden resource coordinates in both orientations',
    (tester) async {
      final xml = File('third_party/eden/res/values/integers.xml')
          .readAsStringSync();
      final positions = {
        for (final match in RegExp(
          r'<integer name="([A-Z_]+)">(\d+)</integer>',
        ).allMatches(xml))
          match[1]!: int.parse(match[2]!) / 1000,
      };
      const resourceIds = {
        'east': 'BUTTON_A',
        'south': 'BUTTON_B',
        'north': 'BUTTON_X',
        'west': 'BUTTON_Y',
        'start': 'BUTTON_PLUS',
        'select': 'BUTTON_MINUS',
        'l1': 'BUTTON_L',
        'r1': 'BUTTON_R',
        'l2': 'BUTTON_ZL',
        'r2': 'BUTTON_ZR',
        'l3': 'BUTTON_STICK_L',
        'r3': 'BUTTON_STICK_R',
        'leftStick': 'STICK_L',
        'rightStick': 'STICK_R',
        'dpad': 'COMBINED_DPAD',
      };
      for (final size in [const Size(432, 936), const Size(936, 432)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ControllerCanvas(profile: ControllerProfile(name: 'Eden')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final suffix = size.width > size.height ? '' : '_PORTRAIT';
        for (final entry in resourceIds.entries) {
          final center = tester.getCenter(
            find.byKey(ValueKey('control-${entry.key}')),
          );
          expect(
            center.dx,
            closeTo(positions['${entry.value}_X$suffix']! * size.width, .01),
          );
          expect(
            center.dy,
            closeTo(positions['${entry.value}_Y$suffix']! * size.height, .01),
          );
        }
        expect(find.byKey(const ValueKey('control-home')), findsNothing);
        expect(find.byKey(const ValueKey('control-capture')), findsNothing);
        final shoulder = tester.getSize(
          find.byKey(const ValueKey('control-l1')),
        );
        expect(shoulder.width, closeTo(432 * .26, .01));
        expect(
          shoulder.width / shoulder.height,
          closeTo(244.91 / 98.58, .0001),
        );
        final stick = tester.getSize(
          find.byKey(const ValueKey('control-leftStick')),
        );
        expect(stick.width, closeTo(432 * .3, .01));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );

  test(
    'old custom positions upgrade without losing mappings or sensitivity',
    () {
      final profile = ControllerProfile(name: 'Saved');
      profile.leftStick.sensitivity = 1.7;
      profile.bindings['east'] = KeyBinding(9, 2);
      final json = profile.toJson()..remove('layoutRevision');
      (json['portrait'] as Map)['east'] = ControlPlacement(.1, .1).toJson();
      final store = ProfileStore.decode(
        jsonEncode({
          'schema': 1,
          'selected': 0,
          'profiles': [json],
        }),
      );
      final upgraded = store.profiles.first;
      expect(upgraded.portrait['east']!.x, .84);
      expect(upgraded.portrait['east']!.y, .84);
      expect(upgraded.leftStick.sensitivity, 1.7);
      expect(upgraded.bindings['east']!.usage, 9);
      expect(upgraded.bindings['east']!.modifiers, 2);
    },
  );

  testWidgets('Eden triggers use buttons with full press and neutral release', (
    tester,
  ) async {
    final profile = ControllerProfile(name: 'Eden');
    final input = ControllerInput(profile);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ControllerCanvas(profile: profile, input: input),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('control-l2'))),
    );
    await tester.pumpAndSettle();
    expect(input.packet()[11], 255);
    expect(
      find.byWidgetPredicate(
        (w) => w is EdenArtwork && w.name == 'zl_trigger_depressed',
      ),
      findsOneWidget,
    );
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(input.packet()[11], 0);
    expect(input.packet()[1] & 1, 0);
    input.dispose();
  });
}
