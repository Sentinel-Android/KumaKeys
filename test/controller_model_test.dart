import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/controller_model.dart';

void main() {
  test('radial dead zone, gain, response and inversion', () {
    final s = StickSettings(deadZone: .2);
    expect(s.apply(.1, .1), (0, 0));
    expect(s.apply(.6, 0).$1, closeTo(.5, 1e-9));
    s.curve = 2;
    expect(s.apply(.6, 0).$1, closeTo(.25, 1e-9));
    s.sensitivity = 2;
    s.invertX = true;
    expect(s.apply(.6, 0).$1, closeTo(-.5, 1e-9));
    expect(s.apply(10, 10).$1.abs(), lessThanOrEqualTo(1));
  });
  test('PC keys bypass touch sensitivity and use full radial deflection', () {
    final p = ControllerProfile(name: 'test');
    p.leftStick.sensitivity = .25;
    final i = ControllerInput(p);
    i.key(26, true);
    expect(i.axis(true), (0, -1));
    i.key(7, true);
    expect(i.axis(true).$1, closeTo(.70710678, 1e-7));
    expect(i.axis(true).$2, closeTo(-.70710678, 1e-7));
    i.clear();
    expect(i.axis(true), (0, 0));
  });
  test('generic report encodes button usages, signed axes, hat and independent triggers', () {
    final i = ControllerInput(
      ControllerProfile(name: 'test', leftStick: StickSettings(deadZone: 0)),
    );
    expect(i.packet(), ControllerInput.neutral(OutputMode.gamepad));
    i.action('west', 1);
    i.action('l1', 1);
    i.action('l2', .7);
    i.action('r2', .2);
    i.stick(true, -1, 0);
    final p = i.packet(), b = ByteData.sublistView(i.packet());
    expect(b.getUint16(0, Endian.little), (1 << 3) | (1 << 6) | (1 << 8));
    expect(p[2], 8);
    expect(b.getInt16(3, Endian.little), -32767);
    expect(p[11], 179);
    expect(p[12], 51);
    i.dpad(1, -1);
    expect(i.packet()[2], 1);
    i.dpad(0, 0);
    expect(i.packet()[2], 8);
  });
  test(
    'keyboard holds modifiers, shares bindings and reports six-key overflow',
    () {
      final p = ControllerProfile(name: 'test', mode: OutputMode.keyboard);
      p.bindings['south'] = KeyBinding(4, 2);
      p.bindings['east'] = KeyBinding(4);
      final i = ControllerInput(p);
      i.action('south', 1);
      i.action('east', 1);
      expect(i.packet(), [2, 0, 4, 0, 0, 0, 0, 0]);
      i.action('south', 0);
      expect(i.packet(), [0, 0, 4, 0, 0, 0, 0, 0]);
      i.key(224, true);
      expect(i.packet()[0], 1);
      for (var k = 5; k < 12; k++) {
        i.key(k, true);
      }
      expect(i.packet().skip(2), everyElement(1));
      i.clear();
      expect(i.packet(), List.filled(8, 0));
    },
  );
  test('profiles persist orientations, mappings and stick settings', () {
    final s = ProfileStore.defaults();
    s.profiles.add(s.profiles.first.copy()..name = 'Custom');
    s.selected = 1;
    final p = s.profiles[1];
    p.leftStick.sensitivity = 1.6;
    p.portrait['south']!.x = .3;
    p.landscape['south']!.visible = false;
    p.pcBindings['south'] = 30;
    p.bindings['south'] = KeyBinding(6, 3);
    final restored = ProfileStore.decode(s.encode()),
        r = ProfileStore.decode(s.encode()).profiles[1];
    expect(restored.selected, 1);
    expect(r.leftStick.sensitivity, 1.6);
    expect(r.portrait['south']!.x, .3);
    expect(r.landscape['south']!.visible, false);
    expect(r.pcBindings['south'], 30);
    expect(r.bindings['south']!.modifiers, 3);
    expect(() => ProfileStore.decode('{"schema":99}'), throwsFormatException);
  });
  test(
    'backpressure coalesces analog samples but retains press/release edges',
    () async {
      final sent = <Uint8List>[], first = Completer<void>();
      final pump = ReportPump((p) async {
        sent.add(p);
        if (sent.length == 1) await first.future;
      }, (e) => fail('$e'));
      final i = ControllerInput(
        ControllerProfile(name: 'test', leftStick: StickSettings(deadZone: 0)),
      );
      pump.add(i.packet());
      i.stick(true, .2, 0);
      pump.add(i.packet());
      i.stick(true, .5, 0);
      pump.add(i.packet());
      i.action('south', 1);
      pump.add(i.packet());
      i.action('south', 0);
      pump.add(i.packet());
      first.complete();
      await Future<void>.delayed(Duration.zero);
      expect(sent.length, 4);
      expect(sent[2][0] & 1, 1);
      expect(sent[3][0] & 1, 0);
      expect(ByteData.sublistView(sent[1]).getInt16(3, Endian.little), 16384);
      pump.close();
      pump.add(i.packet());
      expect(sent.length, 4);
    },
  );
}
