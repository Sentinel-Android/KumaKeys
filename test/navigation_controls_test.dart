import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/app_settings.dart';
import 'package:device_controller/control_options.dart';
import 'package:device_controller/main.dart';
import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/controller_model.dart';
import 'package:device_controller/layout_editor.dart';

class _Appearance implements AppearanceStore {
  @override
  Future<String?> read() async => 'system';
  @override
  Future<void> write(String mode) async {}
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.aditusan.devicecontroller/control');

  testWidgets('Android navigation area follows the app mode across routes', (
    t,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final settings = AppSettings(store: _Appearance());
    await settings.load();
    final sent = <Map<dynamic, dynamic>>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'getState')
        return {'status': 'idle', 'pairedDevices': []};
      return null;
    });
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
          sent.add(Map<dynamic, dynamic>.from(call.arguments as Map));
        }
        return null;
      },
    );
    t.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    try {
      await t.pumpWidget(ControllerApp(settings: settings));
      await t.pumpAndSettle();
      SystemUiOverlayStyle style() => t
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.byKey(const ValueKey('android-system-bars')),
          )
          .value;
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await settings.setThemeMode(ThemeMode.dark);
      await t.pumpAndSettle();
      expect(style().systemNavigationBarColor, const Color(0xFF1B160E));
      expect(style().systemNavigationBarIconBrightness, Brightness.light);
      expect(style().systemNavigationBarContrastEnforced, isFalse);
      expect(
        sent.last['systemNavigationBarColor'],
        const Color(0xFF1B160E).toARGB32(),
      );
      expect(
        sent.last['systemNavigationBarIconBrightness'],
        'Brightness.light',
      );
      expect(sent.last['systemNavigationBarContrastEnforced'], isFalse);
      await t.tap(find.byTooltip('Settings'));
      await t.pumpAndSettle();
      expect(style().systemNavigationBarColor, const Color(0xFF1B160E));
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await settings.setThemeMode(ThemeMode.light);
      await t.pumpAndSettle();
      expect(style().systemNavigationBarColor, const Color(0xFFFFF7E8));
      expect(style().systemNavigationBarIconBrightness, Brightness.dark);
      expect(sent.last['systemNavigationBarIconBrightness'], 'Brightness.dark');
      await settings.setThemeMode(ThemeMode.system);
      await t.pumpAndSettle();
      expect(style().systemNavigationBarColor, const Color(0xFF1B160E));
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await t.pumpAndSettle();
      expect(style().systemNavigationBarIconBrightness, Brightness.dark);
      expect(style().systemNavigationBarColor, const Color(0xFFFFF7E8));
      await binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(ControllerScreen), findsOneWidget);
      expect(style().systemNavigationBarIconBrightness, Brightness.dark);
    } finally {
      await t.pumpWidget(const SizedBox());
      await t.pump();
      settings.dispose();
      binding.platformDispatcher.clearPlatformBrightnessTestValue();
      t.view.resetPadding();
      debugDefaultTargetPlatformOverride = null;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    }
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'black fullscreen canvases keep visible system buttons in Light mode',
    (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => null,
      );
      final sent = <Map<dynamic, dynamic>>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setSystemUIOverlayStyle')
            sent.add(Map<dynamic, dynamic>.from(call.arguments as Map));
          return null;
        },
      );
      t.view.padding = const FakeViewPadding(top: 24, bottom: 48);
      try {
        for (final screen in <Widget>[
          ControllerPlayScreen(
            profile: ControllerProfile.preset('Eden'),
            session: 0,
            preview: true,
          ),
          LayoutEditorScreen(profile: ControllerProfile.preset('Eden')),
        ]) {
          await t.pumpWidget(
            MaterialApp(
              theme: controllerTheme(Brightness.light),
              builder: controllerAppBuilder,
              home: screen,
            ),
          );
          await t.pumpAndSettle();
          final style = t
              .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
                find.byKey(const ValueKey('controller-canvas-system-bars')),
              )
              .value;
          expect(style.systemNavigationBarColor, Colors.black);
          expect(style.systemNavigationBarIconBrightness, Brightness.light);
          expect(
            sent.last['systemNavigationBarIconBrightness'],
            'Brightness.light',
          );
          await t.pumpWidget(const SizedBox());
          await t.pump();
        }
      } finally {
        await t.pumpWidget(const SizedBox());
        await t.pump();
        t.view.resetPadding();
        debugDefaultTargetPlatformOverride = null;
        binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      }
      expect(t.takeException(), isNull);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'only the controls toggle on ${platform.name} ${brightness.name}',
        (t) async {
          debugDefaultTargetPlatformOverride = platform;
          var enabled = false, ctrl = false;
          bool? mixed;
          var changes = 0;
          final semantics = t.ensureSemantics();
          try {
            await t.pumpWidget(
              MaterialApp(
                theme: controllerTheme(brightness),
                home: Scaffold(
                  body: StatefulBuilder(
                    builder: (context, update) => Column(
                      children: [
                        ControlSwitch(
                          title: const Text('Relative stick centre'),
                          value: enabled,
                          onChanged: (v) => update(() {
                            enabled = v;
                            changes++;
                          }),
                        ),
                        ControlCheckbox(
                          title: const Text('Ctrl'),
                          value: ctrl,
                          onChanged: (v) => update(() {
                            ctrl = v!;
                            changes++;
                          }),
                        ),
                        ControlCheckbox(
                          title: const Text('Enabled'),
                          leading: true,
                          dense: true,
                          value: mixed,
                          tristate: true,
                          onChanged: (v) => update(() {
                            mixed = v;
                            changes++;
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            await t.pumpAndSettle();
            for (final label in ['Relative stick centre', 'Ctrl', 'Enabled']) {
              await t.tap(find.text(label));
              await t.pump();
            }
            expect(
              changes,
              0,
              reason:
                  'Text and row background must not toggle or select the row.',
            );
            expect(find.byType(SwitchListTile), findsNothing);
            expect(find.byType(CheckboxListTile), findsNothing);
            final toggleRow = find.byType(ControlSwitch);
            expect(
              t.getSemantics(toggleRow).getSemanticsData().label,
              contains('Relative stick centre'),
            );
            await t.tap(find.byType(Switch));
            await t.pumpAndSettle();
            expect(enabled, isTrue);
            final ctrlBox = find.descendant(
              of: find.widgetWithText(ControlCheckbox, 'Ctrl'),
              matching: find.byType(Checkbox),
            );
            await t.tap(ctrlBox);
            await t.pumpAndSettle();
            expect(ctrl, isTrue);
            final mixedBox = find.descendant(
              of: find.widgetWithText(ControlCheckbox, 'Enabled'),
              matching: find.byType(Checkbox),
            );
            await t.tap(mixedBox);
            await t.pumpAndSettle();
            expect(mixed, isFalse);
            expect(changes, 3);
          } finally {
            await t.pumpWidget(const SizedBox());
            await t.pump();
            semantics.dispose();
            debugDefaultTargetPlatformOverride = null;
          }
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
