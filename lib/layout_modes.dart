// SPDX-License-Identifier: GPL-3.0-or-later
// Geometry transcribed from original Eden, Skyline/Strato and Citra sources.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'eden_layout.dart';
import 'citra_positions.dart';

const layoutModes = ['Eden', 'Strato', 'Citra'];
const stratoAspect = 2074 / 874;
const stratoPositions = <String, (double, double)>{
  'east': (.81, .73),
  'south': (.76, .85),
  'north': (.76, .61),
  'west': (.71, .73),
  'left': (.06, .53),
  'up': (.11, .41),
  'right': (.16, .53),
  'down': (.11, .65),
  'l1': (.1, .22),
  'r1': (.9, .22),
  'l2': (.1, .08),
  'r2': (.9, .08),
  'l3': (.12, .87),
  'r3': (.88, .87),
  'start': (.57, .85),
  'select': (.43, .85),
  'menu': (.5, .85),
  'leftStick': (.24, .75),
  'rightStick': (.9, .53),
};
Map<String, (double, double)> modePositions(String mode, bool landscape) =>
    mode == 'Strato'
    ? stratoPositions
    : mode == 'Citra'
    ? citraPositions[landscape]!
    : edenDefaultPositions[landscape]!;
Set<String> modeHidden(String mode) => mode == 'Strato'
    ? {'l3', 'r3'}
    : mode == 'Citra'
    ? {'l2', 'r2', 'rightStick', 'home'}
    : edenDefaultHidden;
String modeArt(String mode, String id) {
  if (mode != 'Citra') return edenArtwork[id]?.$1 ?? '';
  return 'citra/${const {'east': 'button_a', 'south': 'button_b', 'north': 'button_x', 'west': 'button_y', 'l1': 'button_l', 'r1': 'button_r', 'l2': 'button_zl', 'r2': 'button_zr', 'select': 'button_select', 'start': 'button_start', 'home': 'button_home', 'dpad': 'dpad', 'leftStick': 'stick_main_range', 'rightStick': 'stick_c_range'}[id]}';
}

Size modeSize(String mode, String id, Size screen, double scale) {
  if (mode == 'Strato') {
    final w =
        screen.width *
        (id.endsWith('Stick')
            ? .12
            : ['l1', 'r1', 'l2', 'r2'].contains(id)
            ? .105
            : .058) *
        scale;
    return Size(
      w,
      ['l1', 'r1', 'l2', 'r2'].contains(id)
          ? screen.width / stratoAspect * .115 * scale
          : w,
    );
  }
  final art = edenArtwork[id];
  final factor = mode == 'Citra'
      ? (id.endsWith('Stick')
            ? id == 'rightStick'
                  ? .1375
                  : .275
            : id == 'dpad'
            ? .22
            : ['start', 'select', 'home'].contains(id)
            ? .08
            : ['l1', 'r1', 'l2', 'r2'].contains(id)
            ? .18
            : .11)
      : art!.$2;
  final longest = math.min(screen.width, screen.height) * factor * scale;
  final aspect = mode == 'Citra' ? 1.0 : art!.$3;
  return aspect >= 1
      ? Size(longest, longest / aspect)
      : Size(longest * aspect, longest);
}

Rect modeRect(String mode, double x, double y, Size screen, Size size) {
  if (mode == 'Strato' && screen.width > screen.height) {
    final h = screen.width / stratoAspect;
    return Rect.fromCenter(
      center: Offset(x * screen.width, y * h + math.max(0, screen.height - h)),
      width: size.width,
      height: size.height,
    );
  }
  if (mode == 'Citra')
    return Rect.fromLTWH(
      x * screen.width,
      y * screen.height,
      size.width,
      size.height,
    );
  return Rect.fromCenter(
    center: Offset(x * screen.width, y * screen.height),
    width: size.width,
    height: size.height,
  );
}
