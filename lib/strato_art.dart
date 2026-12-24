// SPDX-License-Identifier: MPL-2.0
// Copyright Skyline Team and Contributors. Flutter port of OnScreenButton and
// ic_button/ic_stick/ic_rectangular_button/ic_trigger_button drawables.
import 'package:flutter/material.dart';

class StratoArt extends StatelessWidget {
  final String id, label;
  final bool pressed;
  final double alpha;
  final int backgroundColor, textColor;
  const StratoArt(
    this.id,
    this.label, {
    super.key,
    this.pressed = false,
    this.alpha = 128 / 255,
    this.backgroundColor = 0xffffffff,
    this.textColor = 0xff000000,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final round = !['l1', 'r1', 'l2', 'r2'].contains(id);
      final radius = id == 'l2'
          ? const BorderRadius.only(
              topLeft: Radius.circular(50),
              topRight: Radius.circular(10),
              bottomLeft: Radius.circular(10),
              bottomRight: Radius.circular(10),
            )
          : id == 'r2'
          ? const BorderRadius.only(
              topRight: Radius.circular(50),
              topLeft: Radius.circular(10),
              bottomLeft: Radius.circular(10),
              bottomRight: Radius.circular(10),
            )
          : BorderRadius.circular(10);
      return Opacity(
        opacity: pressed ? alpha / 3 : alpha,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color(backgroundColor),
            shape: round ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: round ? null : radius,
            border: Border.all(
              color: const Color(0x25ffffff),
              width: round ? 2.5 : 2,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: Color(textColor),
                fontFamily: 'Roboto',
                fontFamilyFallback: const ['ControllerSymbols'],
                fontWeight: FontWeight.bold,
                fontSize: c.biggest.shortestSide * .4,
              ),
            ),
          ),
        ),
      );
    },
  );
}
