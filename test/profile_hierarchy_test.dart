import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/control_options.dart';
import 'package:device_controller/controller_model.dart';
import 'package:device_controller/controller_controls.dart';

void main() {
  test('Controller > Profile > Layout shares mappings and response but not geometry', () {
    final store = ProfileStore.defaults();
    final first = store.profiles[store.selected], group = store.activeProfile;
    first.mode = OutputMode.keyboard;
    first.bindings['east'] = KeyBinding(58, 1);
    first.pcBindings['east'] = 66;
    first.leftStick.sensitivity = 1.5;
    first.landscape['east']!.x = .4;
    store.addLayout(ControllerProfile.preset('Eden')..name = 'Second');
    final second = store.profiles[store.selected];
    expect(store.activeProfile.id, group.id);
    expect(group.layoutIds.length, 2);
    expect(identical(first.bindings, second.bindings), true);
    expect(second.bindings['east']!.usage, 58);
    expect(second.pcBindings['east'], 66);
    expect(second.mode, OutputMode.keyboard);
    expect(second.leftStick.sensitivity, 1.5);
    expect(second.landscape['east']!.x, .76);
    second.bindings['east'] = KeyBinding(69, 2);
    expect(first.bindings['east']!.usage, 69);
    store.createProfile('Other game');
    final other = store.profiles[store.selected];
    expect(identical(first.bindings, other.bindings), false);
    expect(other.bindings['east']!.usage, isNot(69));
    store.selectLayout('Citra');
    expect(store.activeProfile.style, 'Citra');
    expect(store.profiles[store.selected].bindings['east']!.usage, 4);
    store.selectProfile(group.id);
    expect(store.profiles[store.selected].id, second.id);
  });
  test('schema 2 saves canonical mappings per profile and remembers each selection', () {
    final store = ProfileStore.defaults();
    store.selectLayout('Strato');
    store.createProfile('Racing');
    final group = store.activeProfile;
    store.profiles[store.selected].bindings['south'] = KeyBinding(59, 4);
    store.addLayout(ControllerProfile.preset('Strato')..name = 'Wide grip');
    final id = store.profiles[store.selected].id;
    store.selectLayout('Citra');
    store.selectLayout('Strato');
    expect(store.activeProfile.id, group.id);
    expect(store.profiles[store.selected].id, id);
    final json = jsonDecode(store.encode()) as Map;
    expect(json['schema'], 2);
    expect(
      (json['profiles'] as List).every(
        (p) => !(p as Map).containsKey('bindings'),
      ),
      true,
    );
    final restored = ProfileStore.decode(store.encode());
    expect(restored.activeProfile.id, group.id);
    expect(restored.activeProfile.layoutIds.length, 2);
    expect(restored.profiles[restored.selected].id, id);
    for (final p in restored.profiles.where(
      (p) => restored.belongsToActiveProfile(p),
    )) {
      expect(p.bindings['south']!.usage, 59);
      expect(p.bindings['south']!.modifiers, 4);
    }
  });
  test(
    'schema 1 migration preserves differing mappings as separate profiles',
    () {
      final a = ControllerProfile.preset('Eden')..name = 'Original',
          b = ControllerProfile.preset('Eden')..name = 'Different maps',
          c = ControllerProfile.preset('Eden')..name = 'Other position';
      b.bindings['east'] = KeyBinding(69, 5);
      b.pcBindings['east'] = 64;
      c.landscape['east']!.x = .2;
      final restored = ProfileStore.decode(
        jsonEncode({
          'schema': 1,
          'selected': 1,
          'profiles': [
            a.toJson(),
            b.toJson(),
            c.toJson(),
            ControllerProfile.preset('Strato').toJson(),
            ControllerProfile.preset('Citra').toJson(),
          ],
        }),
      );
      expect(restored.groups.where((g) => g.style == 'Eden').length, 2);
      expect(restored.activeProfile.layoutIds, [b.id]);
      expect(restored.profiles[restored.selected].bindings['east']!.usage, 69);
      final common = restored.groups.firstWhere(
        (g) => g.layoutIds.contains(a.id),
      );
      expect(common.layoutIds, contains(c.id));
      expect(
        restored.profiles.firstWhere((p) => p.id == c.id).landscape['east']!.x,
        .2,
      );
      final roundTrip = ProfileStore.decode(restored.encode());
      expect(roundTrip.activeProfile.settings.bindings['east']!.modifiers, 5);
    },
  );
  test('deleting one layout or profile preserves unrelated profiles and controller defaults', () {
    final s = ProfileStore.defaults();
    final original = s.activeProfile.id;
    s.createProfile('Game');
    final g = s.activeProfile;
    s.addLayout(ControllerProfile.preset('Eden')..name = 'Extra');
    s.deleteActiveLayout();
    expect(g.layoutIds.length, 1);
    expect(s.deleteActiveLayout, throwsStateError);
    s.deleteActiveProfile();
    expect(s.activeProfile.id, original);
    expect(s.profiles.map((p) => p.style), ['Eden', 'Strato', 'Citra']);
    expect(s.deleteActiveProfile, throwsStateError);
  });
  test('legacy duplicate layout identities are repaired without discarding layouts', () {
    final a = ControllerProfile.preset('Eden'),
        b = ControllerProfile.preset('Eden')..name = 'Copy';
    b.id = a.id;
    final s = ProfileStore.decode(
      jsonEncode({
        'schema': 1,
        'selected': 0,
        'profiles': [a.toJson(), b.toJson()],
      }),
    );
    expect(s.profiles.map((p) => p.id).toSet().length, s.profiles.length);
    expect(s.groups.first.layoutIds.length, 2);
    expect(() => ProfileStore.decode(s.encode()), returnsNormally);
  });
  testWidgets(
    'profile manager creates a profile with two layouts and saves shared mappings',
    (tester) async {
      final store = ProfileStore.defaults();
      String? saved;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, (call) async {
            if (call.method == 'saveProfiles')
              saved = (call.arguments as Map)['json'] as String;
            return null;
          });
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProfileEditor(
                      profile: store.profiles.first,
                      store: store,
                    ),
                  ),
                ),
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New profile'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Racing');
      await tester.tap(find.text('Create profile'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('New'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();
      expect(store.activeProfile.name, 'Racing');
      expect(store.activeProfile.layoutIds.length, 2);
      await tester.tap(find.text('Mappings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keyboard'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('mapping-south')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mapping-south')));
      await tester.pumpAndSettle();
      tester
          .widget<DropdownButtonFormField<int>>(
            find.byType(DropdownButtonFormField<int>),
          )
          .onChanged!(58);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ControlCheckbox, 'Ctrl'),
          matching: find.byType(Checkbox),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final restored = ProfileStore.decode(saved!);
      expect(restored.activeProfile.name, 'Racing');
      expect(restored.activeProfile.layoutIds.length, 2);
      for (final p in restored.profiles.where(
        (p) => restored.belongsToActiveProfile(p),
      )) {
        expect(p.mode, OutputMode.keyboard);
        expect(p.bindings['south']!.usage, 58);
        expect(p.bindings['south']!.modifiers, 1);
      }
      await tester.pumpWidget(const SizedBox());
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controllerChannel, null);
    },
  );
}
