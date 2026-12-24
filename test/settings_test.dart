import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/app_settings.dart';
import 'package:device_controller/main.dart';

class MemoryAppearance implements AppearanceStore {
  String value = 'system';
  bool fail = false;
  Completer<String?>? pending;
  final writes = <String>[];
  @override
  Future<String?> read() async => pending?.future ?? value;
  @override
  Future<void> write(String mode) async {
    if (fail) throw PlatformException(code: 'disk');
    writes.add(mode);
    value = mode;
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.aditusan.devicecontroller/control');
  setUpAll(() async {
    registerAppLicences();
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk != null) {
      for (final entry in {
        'Roboto': 'Roboto-Regular.ttf',
        'Segoe UI': 'Roboto-Regular.ttf',
        'MaterialIcons': 'MaterialIcons-Regular.otf',
      }.entries) {
        final file = File(
          '$sdk/bin/cache/artifacts/material_fonts/${entry.value}',
        );
        if (file.existsSync()) {
          final data = await file.readAsBytes();
          await (FontLoader(
            entry.key,
          )..addFont(Future.value(ByteData.view(data.buffer)))).load();
        }
      }
    }
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'late initial read cannot override a user-selected appearance',
    () async {
      final store = MemoryAppearance()..pending = Completer<String?>();
      final settings = AppSettings(store: store);
      final loading = settings.load();
      await settings.setThemeMode(ThemeMode.dark);
      store.pending!.complete('light');
      await loading;
      expect(settings.themeMode, ThemeMode.dark);
      expect(store.value, 'dark');
      settings.dispose();
    },
  );

  test(
    'rapid changes are persisted in order and failed save rolls back',
    () async {
      final store = MemoryAppearance();
      final settings = AppSettings(store: store);
      await settings.load();
      await Future.wait([
        settings.setThemeMode(ThemeMode.dark),
        settings.setThemeMode(ThemeMode.light),
        settings.setThemeMode(ThemeMode.system),
      ]);
      expect(store.writes, ['dark', 'light', 'system']);
      store.fail = true;
      await expectLater(
        settings.setThemeMode(ThemeMode.dark),
        throwsA(isA<PlatformException>()),
      );
      expect(settings.themeMode, ThemeMode.system);
      store.fail = false;
      await settings.setThemeMode(ThemeMode.light);
      final reopened = AppSettings(store: store);
      await reopened.load();
      expect(reopened.themeMode, ThemeMode.light);
      settings.dispose();
      reopened.dispose();
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    testWidgets('settings, licences and persisted themes on ${platform.name}', (
      t,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      final store = MemoryAppearance();
      final settings = AppSettings(store: store);
      await settings.load();
      final calls = <String>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        if (call.method == 'getState')
          return {
            'status': 'connected',
            'session': 1,
            'peerName': 'Receiving phone',
            'pairedDevices': [],
            'deviceName': 'Test controller',
          };
        return null;
      });
      t.view.physicalSize = platform == TargetPlatform.windows
          ? const Size(1200, 850)
          : const Size(412, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final repaint = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: repaint,
          child: ControllerApp(settings: settings),
        ),
      );
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      final homeState = t.state(find.byType(ControllerScreen));
      await t.tap(find.byTooltip('Settings'));
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Licences'), findsOneWidget);
      expect(find.textContaining('Shizuku'), findsNothing);
      expect(find.textContaining('companion'), findsNothing);
      final dropdown = find.byType(DropdownButtonFormField<ThemeMode>);
      Future<void> choose(String label) async {
        await t.tap(dropdown);
        await t.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 5),
        );
        await t.tap(find.text(label).last);
        await t.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 5),
        );
      }

      await choose('Dark');
      expect(settings.themeMode, ThemeMode.dark);
      expect(
        Theme.of(t.element(find.byType(SettingsScreen))).brightness,
        Brightness.dark,
      );
      expect(
        Theme.of(t.element(find.byType(SettingsScreen)))
            .scaffoldBackgroundColor,
        const Color(0xFF1B160E),
      );
      expect(store.value, 'dark');
      await t.runAsync(() async {
        final boundary =
            repaint.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final dir = Directory('build/previews')..createSync(recursive: true);
        File('${dir.path}/settings-${platform.name}-dark.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
      debugPrint('Captured ${platform.name} dark appearance.');
      await choose('Light');
      expect(
        Theme.of(t.element(find.byType(SettingsScreen))).brightness,
        Brightness.light,
      );
      await choose('System');
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expect(
        Theme.of(t.element(find.byType(SettingsScreen))).brightness,
        Brightness.dark,
      );
      binding.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expect(
        Theme.of(t.element(find.byType(SettingsScreen))).brightness,
        Brightness.light,
      );
      binding.platformDispatcher.clearPlatformBrightnessTestValue();
      await t.runAsync(() async {
        final entries = await LicenseRegistry.licenses.toList();
        expect(
          entries.any(
            (e) =>
                e.packages.contains('Device Controller / Eden / Citra overlay'),
          ),
          isTrue,
        );
      });
      final ownLicence = await t.runAsync(
        () async => (await LicenseRegistry.licenses.toList()).firstWhere(
          (entry) => entry.packages.contains(
            'Device Controller / Eden / Citra overlay',
          ),
        ),
      );
      expect(
        ownLicence!.paragraphs.any(
          (p) => p.text.contains('GNU GENERAL PUBLIC LICENSE'),
        ),
        isTrue,
      );
      debugPrint('Loaded bundled licences for ${platform.name}.');
      Future<void> settleLicences() async {
        await t.pump();
        for (var pass = 0; pass < 40; pass++) {
          // Flutter parses dependency notices off-thread; let real IO finish.
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await t.pump(const Duration(milliseconds: 100));
          if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
        }
      }

      await t.tap(find.text('Open source licences'));
      await settleLicences();
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expect(find.byType(LicensePage), findsOneWidget);
      expect(
        find.widgetWithText(
          ListTile,
          'Device Controller / Eden / Citra overlay',
        ),
        findsOneWidget,
      );
      await t.tap(
        find.widgetWithText(
          ListTile,
          'Device Controller / Eden / Citra overlay',
        ),
      );
      await settleLicences();
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expect(
        find.textContaining('Device Controller third-party notices'),
        findsWidgets,
      );
      if (platform == TargetPlatform.android) {
        await t.pageBack();
        await t.pumpAndSettle();
      }
      await t.pageBack();
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      store.fail = true;
      await choose('Dark');
      expect(settings.themeMode, ThemeMode.system);
      expect(
        find.text('Could not save the appearance setting.'),
        findsOneWidget,
      );
      await t.pageBack();
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 5),
      );
      expect(t.state(find.byType(ControllerScreen)), same(homeState));
      expect(calls, isNot(contains('stop')));
      expect(calls, isNot(contains('stopController')));
      expect(calls, isNot(contains('saveProfiles')));
      await t.pumpWidget(const SizedBox());
      await t.pump();
      settings.dispose();
      debugDefaultTargetPlatformOverride = null;
      expect(t.takeException(), isNull);
    });
  }
}
