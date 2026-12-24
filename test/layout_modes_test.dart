import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/controller_model.dart';
import 'package:device_controller/eden_controls.dart';
import 'package:device_controller/layout_modes.dart';

void main() {
  test(
    'mode profiles persist independent choices even with matching names',
    () {
      final store = ProfileStore.defaults();
      final custom = store.profiles[0].copy()
        ..id = ControllerProfile.newId()
        ..name = 'Custom';
      custom.portrait['east']!.x = .4;
      store.profiles.add(custom);
      store.selected = 3;
      store.rememberSelection();
      store.selectLayout('Strato');
      store.profiles[store.selected].name = 'Custom';
      store.selectLayout('Eden');
      expect(store.profiles[store.selected].id, custom.id);
      final loaded = ProfileStore.decode(store.encode());
      loaded.selectLayout('Strato');
      expect(loaded.profiles[loaded.selected].style, 'Strato');
      loaded.selectLayout('Eden');
      expect(loaded.profiles[loaded.selected].id, custom.id);
      expect(loaded.profiles[loaded.selected].portrait['east']!.x, .4);
    },
  );
  setUpAll(() async {
    await (FontLoader(
      'ControllerSymbols',
    )..addFont(rootBundle.load('assets/fonts/DejaVuSans.ttf'))).load();
    final sdk = Platform.environment['FLUTTER_ROOT'];
    if (sdk != null) {
      final file = File(
        '$sdk/engine/src/flutter/txt/third_party/fonts/Roboto-Regular.ttf',
      );
      if (file.existsSync())
        await (FontLoader('Roboto')..addFont(
              Future.value(ByteData.sublistView(file.readAsBytesSync())),
            ))
            .load();
    }
  });
  test('three modes retain independent source defaults and editing ranges', () {
    expect(ControllerProfile.fromJson({'gridSize': 1}).gridSize, 16);
    expect(ControllerProfile.fromJson({'gridSize': 999}).gridSize, 128);
    final store = ProfileStore.defaults();
    expect(store.profiles.map((p) => p.style), ['Eden', 'Strato', 'Citra']);
    final eden = store.profiles[0],
        strato = store.profiles[1],
        citra = store.profiles[2];
    expect(strato.portrait['east']!.x, .81);
    expect(citra.portrait['east']!.x, .81);
    expect(citra.landscape['east']!.x, .93);
    expect(eden.portrait['east']!.x, .84);
    expect(strato.portrait['east']!.opacity, 128 / 255);
    expect(citra.portrait['rightStick']!.visible, false);
    eden.portrait['east']!.scale = 4;
    strato.portrait['east']!.scale = 2.5;
    strato.portrait['east']!.opacity = 0;
    citra.overlayScale = 150;
    final restored = ProfileStore.decode(store.encode());
    expect(restored.profiles[0].portrait['east']!.scale, 4);
    expect(restored.profiles[1].portrait['east']!.scale, 2.5);
    expect(restored.profiles[1].portrait['east']!.opacity, 0);
    expect(restored.profiles[2].overlayScale, 150);
    expect(restored.profiles[2].portrait['east']!.scale, 1);
  });

  testWidgets(
    'each source layout drives HID buttons and keys in both orientations',
    (tester) async {
      final boundary = GlobalKey();
      for (final mode in layoutModes) {
        for (final size in [const Size(936, 432), const Size(432, 936)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          final profile = ControllerProfile.preset(mode),
              input = ControllerInput(ControllerProfile.preset(mode));
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: RepaintBoundary(
                  key: boundary,
                  child: ControllerCanvas(profile: profile, input: input),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final center = tester.getCenter(
            find.byKey(const ValueKey('control-east')),
          );
          final g = await tester.startGesture(center);
          await tester.pumpAndSettle();
          expect(input.packet()[0] & 2, 2, reason: mode);
          await g.cancel();
          await tester.pumpAndSettle();
          expect(input.packet()[0], 0);
          input.profile.mode = OutputMode.keyboard;
          final k = await tester.startGesture(center);
          await tester.pumpAndSettle();
          expect(
            input.packet().skip(2),
            contains(input.profile.bindings['east']!.usage),
          );
          await k.cancel();
          await tester.pumpAndSettle();
          expect(input.packet().skip(2), everyElement(0));
          if (mode == 'Strato') {
            input.profile.mode = OutputMode.gamepad;
            final d = await tester.startGesture(
              tester.getCenter(find.byKey(const ValueKey('control-up'))),
            );
            await tester.pump();
            expect(input.packet()[2], 0);
            await d.cancel();
            await tester.pump();
            expect(input.packet()[2], 8);
          }
          await tester.runAsync(() async {
            for (final p in Directory(
              'assets/${mode == 'Citra' ? 'citra' : 'eden'}',
            ).listSync().whereType<File>()) {
              if (p.path.endsWith('.png'))
                await precacheImage(
                  AssetImage(p.path),
                  tester.element(find.byType(ControllerCanvas)),
                );
            }
          });
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            final image =
                await (boundary.currentContext!.findRenderObject()
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              'build/previews/$mode-${size.width > size.height ? 'landscape' : 'portrait'}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          input.dispose();
        }
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
