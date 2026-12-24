import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:device_controller/control_options.dart';
import 'package:device_controller/controller_model.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/phone_mappings.dart';
import 'package:device_controller/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

int buttons(ControllerInput input) =>
    ByteData.sublistView(input.packet()).getUint16(0, Endian.little);
int axis(ControllerInput input, int index) =>
    ByteData.sublistView(input.packet()).getInt16(3 + index * 2, Endian.little);

void main() {
  test(
    'phone rows match supported controls including optional hidden controls',
    () {
      for (final style in ['Eden', 'Strato', 'Citra']) {
        final groups = phoneMappingSections(style);
        final grouped = groups.values.expand((a) => a).toList();
        expect(grouped.toSet().length, grouped.length);
        expect(grouped.toSet(), phoneMappingActions(style).toSet());
        expect(
          groups.keys,
          style == 'Citra'
              ? [
                  'Circle pad',
                  'C-stick',
                  'D-pad',
                  'Buttons',
                  'Shoulders',
                  'Other buttons',
                ]
              : [
                  'Left stick',
                  'Right stick',
                  'D-pad',
                  'Buttons',
                  'Shoulders',
                  'Other buttons',
                ],
        );
      }
      expect(phoneMappingActions('Eden').length, 26);
      expect(phoneMappingActions('Strato').length, 24);
      expect(phoneMappingActions('Citra').length, 23);
      expect(phoneMappingActions('Strato'), containsAll(['l3', 'r3']));
      expect(phoneMappingActions('Strato'), isNot(contains('capture')));
      expect(phoneMappingActions('Citra'), isNot(contains('l3')));
      expect(phoneMappingActions('Citra'), isNot(contains('r3')));
      expect(phoneMappingActions('Citra'), isNot(contains('capture')));
      expect(
        phoneMappingActions('Citra'),
        containsAll(['l2', 'r2', 'home', 'rightUp']),
      );
      expect(phoneActionName('leftUp', style: 'Citra'), 'Circle pad up');
      expect(phoneActionName('rightLeft', style: 'Citra'), 'C-stick left');
      expect(phoneActionName('start', style: 'Citra'), 'Start');
    },
  );

  test(
    'legacy maps keep keyboard choices and get identity gamepad defaults',
    () {
      final store = ProfileStore.defaults();
      store.profiles.first.bindings['east'] = KeyBinding(58, 5);
      final legacy = jsonDecode(store.encode()) as Map;
      for (final group in legacy['groups']) {
        (group['input'] as Map).remove('gamepadBindings');
      }
      final old = ProfileStore.decode(jsonEncode(legacy));
      expect(old.profiles.first.gamepadBindings, {
        for (final a in allActions) a: a,
      });
      expect(old.profiles.first.bindings['east']!.usage, 58);
      expect(old.profiles.first.bindings['east']!.modifiers, 5);
      old.profiles.first.gamepadBindings['east'] = 'l1';
      old.addLayout(ControllerProfile.preset('Eden'));
      final restored = ProfileStore.decode(old.encode());
      expect(
        restored.profiles[restored.selected].gamepadBindings['east'],
        'l1',
      );
      expect(restored.profiles.first.gamepadBindings['east'], 'l1');
      restored.createProfile('Other');
      expect(
        restored.profiles[restored.selected].gamepadBindings['east'],
        'east',
      );
      final invalid = ControllerProfile.fromJson({
        'gamepadBindings': {'east': 'bogus', 'south': ''},
      });
      expect(invalid.gamepadBindings['east'], 'east');
      expect(invalid.gamepadBindings['south'], '');
    },
  );

  test(
    'gamepad swaps route once and duplicate targets release independently',
    () {
      final p = ControllerProfile.preset('Eden');
      p.gamepadBindings['east'] = 'south';
      p.gamepadBindings['south'] = 'east';
      final input = ControllerInput(p);
      input.action('east', 1);
      expect(buttons(input), 1 << buttonBits['south']!);
      input.action('south', 1);
      expect(
        buttons(input),
        (1 << buttonBits['south']!) | (1 << buttonBits['east']!),
      );
      input.clear();
      p.gamepadBindings['south'] = 'south';
      input.action('east', 1);
      input.action('south', 1);
      input.action('east', 0);
      expect(buttons(input), 1 << buttonBits['south']!);
      input.action('south', 0);
      expect(input.packet(), ControllerInput.neutral(OutputMode.gamepad));
      p.gamepadBindings['east'] = '';
      input.action('east', 1);
      expect(input.packet(), ControllerInput.neutral(OutputMode.gamepad));
      input.dispose();
    },
  );

  test('remapped sticks retain analog magnitude and button directions stay circular', () {
    final p = ControllerProfile.preset('Citra');
    p.leftStick.deadZone = 0;
    p.gamepadBindings['leftRight'] = 'rightUp';
    final input = ControllerInput(p)..stick(true, .4, 0);
    expect(axis(input, 0), 0);
    expect(axis(input, 3), (-.4 * 32767).round());
    p.gamepadBindings['leftRight'] = 'l2';
    expect(input.packet()[11], 102);
    expect(buttons(input) & (1 << buttonBits['l2']!), 0);
    input.stick(true, .8, 0);
    expect(input.packet()[11], 204);
    expect(buttons(input) & (1 << buttonBits['l2']!), isNot(0));
    input.clear();
    p.gamepadBindings['east'] = 'leftRight';
    p.gamepadBindings['south'] = 'leftDown';
    input.action('east', 1);
    input.action('south', 1);
    expect(axis(input, 0), (32767 / 1.4142135623730951).round());
    expect(axis(input, 1), axis(input, 0));
    input.clear();
    expect(input.packet(), ControllerInput.neutral(OutputMode.gamepad));
    input.dispose();
  });

  test(
    'keyboard and gamepad maps remain independent when switching output',
    () {
      final p = ControllerProfile.preset('Strato');
      p.gamepadBindings['east'] = 'up';
      p.bindings['east'] = KeyBinding(58, 1);
      final i = ControllerInput(p)..action('east', 1);
      expect(i.packet()[2], 0);
      p.mode = OutputMode.keyboard;
      expect(i.packet()[0], 1);
      expect(i.packet()[2], 58);
      p.mode = OutputMode.gamepad;
      expect(i.packet()[2], 0);
      i.dispose();
      expect(phoneKeyName(KeyBinding(58, 3)), 'Ctrl + Shift + F1');
      expect(phoneKeyName(KeyBinding(0, 2)), 'Shift');
    },
  );

  for (final style in ['Eden', 'Strato', 'Citra']) {
    testWidgets(
      '$style has a single editable assignment in each output mode and saves it',
      (t) async {
        final store = ProfileStore.defaults()..selectLayout(style);
        String? saved;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(controllerChannel, (call) async {
              if (call.method == 'saveProfiles')
                saved = (call.arguments as Map)['json'];
              return null;
            });
        t.view.physicalSize = const Size(432, 936);
        t.view.devicePixelRatio = 1;
        await t.pumpWidget(
          MaterialApp(
            home: ProfileEditor(
              profile: store.profiles[store.selected],
              store: store,
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Mappings'));
        await t.pumpAndSettle();
        expect(find.text('PC input'), findsNothing);
        expect(find.text('Keyboard output'), findsNothing);
        expect(find.byType(PhoneMappings), findsOneWidget);
        await t.ensureVisible(find.byKey(const ValueKey('mapping-east')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('mapping-east')));
        await t.pumpAndSettle();
        t
            .widget<DropdownButtonFormField<String>>(
              find.byKey(const ValueKey('gamepad-action-picker')),
            )
            .onChanged!('l1');
        await t.pumpAndSettle();
        await t.tap(find.text('Apply'));
        await t.pumpAndSettle();
        await t.ensureVisible(find.text('Keyboard'));
        await t.pumpAndSettle();
        await t.tap(find.text('Keyboard'));
        await t.pumpAndSettle();
        await t.ensureVisible(find.byKey(const ValueKey('mapping-east')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('mapping-east')));
        await t.pumpAndSettle();
        t
            .widget<DropdownButtonFormField<int>>(
              find.byType(DropdownButtonFormField<int>),
            )
            .onChanged!(58);
        await t.pumpAndSettle();
        await t.tap(
          find.descendant(
            of: find.widgetWithText(ControlCheckbox, 'Ctrl'),
            matching: find.byType(Checkbox),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Apply'));
        await t.pumpAndSettle();
        await t.tap(find.text('Save'));
        await t.pumpAndSettle();
        final restored = ProfileStore.decode(saved!);
        final p = restored.profiles[restored.selected];
        expect(p.style, style);
        expect(p.gamepadBindings['east'], 'l1');
        expect(p.bindings['east']!.usage, 58);
        expect(p.bindings['east']!.modifiers, 1);
        final i = ControllerInput(p)..action('east', 1);
        expect(i.packet()[0], 1);
        expect(i.packet()[2], 58);
        p.mode = OutputMode.gamepad;
        expect(buttons(i), 1 << buttonBits['l1']!);
        i.dispose();
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
        t.view.resetPhysicalSize();
        t.view.resetDevicePixelRatio();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(controllerChannel, null);
      },
    );
  }

  testWidgets('phone mapping rows wrap on narrow screens and render both modes', (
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, (call) async => null);
    await t.pumpWidget(const ControllerApp());
    await t.pumpAndSettle();
    final theme = t.widget<MaterialApp>(find.byType(MaterialApp)).theme;
    for (final width in [320.0, 432.0]) {
      t.view.physicalSize = Size(width, 936);
      t.view.devicePixelRatio = 1;
      for (final style in ['Eden', 'Strato', 'Citra']) {
        for (final mode in OutputMode.values) {
          final p = ControllerProfile.preset(style)..mode = mode;
          await t.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Scaffold(
                body: SafeArea(
                  child: SingleChildScrollView(
                    child: RepaintBoundary(
                      key: const ValueKey('phone-render'),
                      child: ColoredBox(
                        color: theme!.scaffoldBackgroundColor,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: PhoneMappings(profile: p, onChanged: () {}),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          for (final group in phoneMappingSections(style).entries) {
            final section = find.byKey(
              ValueKey('mapping-section-${group.key}'),
            );
            expect(section, findsOneWidget);
            for (final action in group.value) {
              expect(
                find.descendant(
                  of: section,
                  matching: find.byKey(ValueKey('mapping-$action')),
                ),
                findsOneWidget,
              );
            }
          }

          expect(
            find.byKey(const ValueKey('mapping-row-l3')),
            style == 'Citra' ? findsNothing : findsOneWidget,
          );
          if (width == 432) {
            await t.runAsync(() async {
              final image = await t
                  .renderObject<RenderRepaintBoundary>(
                    find.byKey(const ValueKey('phone-render')),
                  )
                  .toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final f = File('build/previews/phone-$style-${mode.name}.png');
              await f.parent.create(recursive: true);
              await f.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        }
      }
    }
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, null);
  });
}
