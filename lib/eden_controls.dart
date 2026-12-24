// Copyright 2025-2026 Eden Emulator Project and Device Controller contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Flutter port of Eden's InputOverlay and InputOverlayDrawable* classes.
// Original sources, vector artwork and attribution are in third_party/eden.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'controller_model.dart';
import 'eden_layout.dart';
import 'layout_modes.dart';
import 'strato_art.dart';

class EdenArtwork extends StatelessWidget {
  final String name;
  const EdenArtwork(this.name, {super.key});
  @override
  Widget build(BuildContext context) => Image.asset(
    name.contains('/') ? 'assets/$name.png' : 'assets/eden/$name.png',
    fit: BoxFit.fill,
    gaplessPlayback: true,
    filterQuality: FilterQuality.medium,
    excludeFromSemantics: true,
  );
}

// Eden scales the longest edge against the shorter screen dimension. Shoulder
// controls retain their rectangular vector aspect ratio; they are not squares.
Size edenControlSize(String id, Size surface, double individualScale) {
  final art = edenArtwork[id]!;
  final longest =
      math.min(surface.width, surface.height) * art.$2 * individualScale;
  return art.$3 >= 1
      ? Size(longest, longest / art.$3)
      : Size(longest * art.$3, longest);
}

class ControllerCanvas extends StatelessWidget {
  final ControllerProfile profile;
  final ControllerInput? input;
  final bool editing;
  final String? selected;
  final Set<String>? selectedControls;
  final void Function(String, Offset, Size)? onMove;
  final ValueChanged<String>? onSelect;
  final VoidCallback? onChanged, onMenu;
  const ControllerCanvas({
    super.key,
    required this.profile,
    this.input,
    this.editing = false,
    this.selected,
    this.selectedControls,
    this.onMove,
    this.onSelect,
    this.onChanged,
    this.onMenu,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final surface = constraints.biggest;
      final layout = surface.width > surface.height
          ? profile.landscape
          : profile.portrait;
      return ColoredBox(
        color: Colors.black,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (editing && profile.snapToGrid)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _EdenGrid(
                      profile.style == 'Strato'
                          ? 8
                          : profile.gridSize /
                                View.of(context).devicePixelRatio,
                      View.of(context).devicePixelRatio,
                    ),
                  ),
                ),
              ),
            for (final id in modePositions(
              profile.style,
              surface.width > surface.height,
            ).keys)
              if (layout[id]!.visible || editing)
                Builder(
                  builder: (_) {
                    final p = layout[id]!;
                    final scale =
                        p.scale *
                        (profile.style == 'Strato'
                            ? 1
                            : (profile.overlayScale + 50) / 100);
                    final size = modeSize(profile.style, id, surface, scale);
                    final rect = modeRect(
                      profile.style,
                      p.x,
                      p.y,
                      surface,
                      size,
                    );
                    final name = modeArt(profile.style, id);
                    final strato = profile.style == 'Strato';
                    final citra = profile.style == 'Citra';
                    final isSelected =
                        selectedControls?.contains(id) ?? selected == id;
                    Widget child;
                    if (editing) {
                      child = GestureDetector(
                        key: ValueKey('edit-$id'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelect?.call(id),
                        onPanStart: (_) {
                          if (!(selectedControls != null &&
                              selectedControls!.length > 1 &&
                              selectedControls!.contains(id)))
                            onSelect?.call(id);
                        },
                        onPanUpdate: (event) {
                          if (onMove != null) {
                            onMove!(id, event.delta, surface);
                            return;
                          }
                          p.x = (p.x + event.delta.dx / surface.width).clamp(
                            0,
                            1,
                          );
                          p.y =
                              (p.y +
                                      event.delta.dy /
                                          (strato
                                              ? surface.width / stratoAspect
                                              : surface.height))
                                  .clamp(0, 1);
                          if (profile.style == 'Eden' && profile.snapToGrid) {
                            final step =
                                profile.gridSize /
                                View.of(context).devicePixelRatio;
                            p.x =
                                ((((p.x * surface.width - size.width / 2) /
                                                        step)
                                                    .round() *
                                                step +
                                            size.width / 2) /
                                        surface.width)
                                    .clamp(0, 1);
                            p.y =
                                ((((p.y * surface.height - size.height / 2) /
                                                        step)
                                                    .round() *
                                                step +
                                            size.height / 2) /
                                        surface.height)
                                    .clamp(0, 1);
                          }
                          onChanged?.call();
                        },
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: isSelected || !p.visible
                                ? Border.all(
                                    color: isSelected
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                              .colorScheme
                                              .tertiary,
                                    width: 2,
                                  )
                                : null,
                          ),
                          child: !p.visible
                              ? const SizedBox.expand()
                              : strato
                              ? id.endsWith('Stick')
                                    ? Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Positioned.fill(
                                            child: StratoArt(
                                              id,
                                              '',
                                              alpha: p.opacity,
                                              backgroundColor:
                                                  p.backgroundColor,
                                              textColor: p.textColor,
                                            ),
                                          ),
                                          FractionallySizedBox(
                                            widthFactor: .75,
                                            heightFactor: .75,
                                            child: StratoArt(
                                              id,
                                              id == 'leftStick' ? 'L' : 'R',
                                              alpha: p.opacity,
                                              backgroundColor:
                                                  p.backgroundColor,
                                              textColor: p.textColor,
                                            ),
                                          ),
                                        ],
                                      )
                                    : StratoArt(
                                        id,
                                        profile.label(id),
                                        alpha: p.opacity,
                                        backgroundColor: p.backgroundColor,
                                        textColor: p.textColor,
                                      )
                              : id.endsWith('Stick') && !citra
                              ? const _IdleStick()
                              : EdenArtwork(name),
                        ),
                      );
                    } else if (id.endsWith('Stick')) {
                      child = TouchStick(
                        strato: strato,
                        stratoAlpha: p.opacity,
                        backgroundColor: p.backgroundColor,
                        textColor: p.textColor,
                        relativeCenter: profile.relativeCenter,
                        range: citra ? name : 'joystick_range',
                        knob: citra
                            ? 'citra/${id == 'leftStick' ? 'stick_main' : 'stick_c'}'
                            : strato
                            ? id
                            : 'joystick',
                        pressedKnob: citra
                            ? 'citra/${id == 'leftStick' ? 'stick_main_pressed' : 'stick_c_pressed'}'
                            : 'joystick_depressed',
                        innerScale: strato
                            ? .75
                            : citra
                            ? 1
                            : 1 / 1.66,
                        onClickChanged: strato
                            ? (down) => input?.action(
                                id == 'leftStick' ? 'l3' : 'r3',
                                down ? 1 : 0,
                              )
                            : null,
                        onChanged: (x, y) =>
                            input?.stick(id == 'leftStick', x, y),
                      );
                    } else if (id == 'dpad') {
                      child = TouchDpad(
                        citra: citra,
                        slide: profile.dpadSlide,
                        onChanged: (x, y) => input?.dpad(x, y),
                      );
                    } else {
                      child = TouchButton(
                        label: profile.label(id),
                        artwork: name,
                        stratoId: strato ? id : null,
                        stratoAlpha: p.opacity,
                        backgroundColor: p.backgroundColor,
                        textColor: p.textColor,
                        pressedSuffix: citra ? '_pressed' : '_depressed',
                        held: (input?.value(id) ?? 0) > .5,
                        toggleMode: strato && p.toggleMode && id != 'menu',
                        onChanged: (down) {
                          if (id == 'menu') {
                            if (down) onMenu?.call();
                          } else {
                            input?.action(id, down ? 1 : 0);
                          }
                        },
                      );
                    }
                    return Positioned(
                      key: ValueKey('control-$id'),
                      left: rect.left,
                      top: rect.top,
                      width: size.width,
                      height: size.height,
                      child: Opacity(
                        opacity: editing ? 1 : profile.overlayOpacity,
                        child: child,
                      ),
                    );
                  },
                ),
          ],
        ),
      );
    },
  );
}

class TouchButton extends StatefulWidget {
  final String label, artwork, pressedSuffix;
  final String? stratoId;
  final double stratoAlpha;
  final bool toggleMode;
  final int backgroundColor, textColor;
  final bool held;
  final ValueChanged<bool> onChanged;
  const TouchButton({
    super.key,
    required this.label,
    this.artwork = 'facebutton_a',
    this.pressedSuffix = '_depressed',
    this.stratoId,
    this.stratoAlpha = 128 / 255,
    this.backgroundColor = 0xffffffff,
    this.textColor = 0xff000000,
    this.toggleMode = false,
    this.held = false,
    required this.onChanged,
  });
  @override
  State<TouchButton> createState() => _TouchButtonState();
}

class _TouchButtonState extends State<TouchButton> {
  final pointers = <int>{};
  bool toggled = false;
  void change(int pointer, bool down) {
    if (!mounted) return;
    final before = pointers.isNotEmpty;
    down ? pointers.add(pointer) : pointers.remove(pointer);
    if (widget.toggleMode) {
      if (!before && down) {
        toggled = !toggled;
        widget.onChanged(toggled);
      }
    } else if (before != pointers.isNotEmpty)
      widget.onChanged(pointers.isNotEmpty);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    button: true,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => change(e.pointer, true),
      onPointerUp: (e) => change(e.pointer, false),
      onPointerCancel: (e) => change(e.pointer, false),
      child: widget.stratoId != null
          ? StratoArt(
              widget.stratoId!,
              widget.label,
              pressed:
                  (widget.toggleMode ? toggled : pointers.isNotEmpty) ||
                  widget.held,
              backgroundColor: widget.backgroundColor,
              textColor: widget.textColor,
              alpha: widget.stratoAlpha,
            )
          : EdenArtwork(
              '${widget.artwork}${pointers.isNotEmpty || widget.held ? widget.pressedSuffix : ''}',
            ),
    ),
  );
}

class _IdleStick extends StatelessWidget {
  const _IdleStick();
  @override
  Widget build(BuildContext context) => const Stack(
    alignment: Alignment.center,
    children: [
      Positioned.fill(child: EdenArtwork('joystick_range')),
      FractionallySizedBox(
        widthFactor: 1 / 1.66,
        heightFactor: 1 / 1.66,
        child: EdenArtwork('joystick'),
      ),
    ],
  );
}

class TouchStick extends StatefulWidget {
  final void Function(double, double) onChanged;
  final ValueChanged<bool>? onClickChanged;
  final String range, knob, pressedKnob;
  final double innerScale, stratoAlpha;
  final int backgroundColor, textColor;
  final bool strato, relativeCenter;
  const TouchStick({
    super.key,
    required this.onChanged,
    this.onClickChanged,
    this.range = 'joystick_range',
    this.knob = 'joystick',
    this.pressedKnob = 'joystick_depressed',
    this.innerScale = 1 / 1.66,
    this.stratoAlpha = 128 / 255,
    this.backgroundColor = 0xffffffff,
    this.textColor = 0xff000000,
    this.strato = false,
    this.relativeCenter = true,
  });
  @override
  State<TouchStick> createState() => _TouchStickState();
}

class _TouchStickState extends State<TouchStick> {
  int? pointer;
  Offset value = Offset.zero;
  Offset? origin;
  DateTime? lastDown, lastUp;
  bool clicking = false;
  void update(PointerEvent event, Size size) {
    if (!mounted || pointer != event.pointer) return;
    final displacement = event.localPosition - origin!;
    final x = displacement.dx / (size.width / 2),
        y = displacement.dy / (size.height / 2);
    final radius = math.max(1, math.sqrt(x * x + y * y));
    setState(() => value = Offset(x / radius, y / radius));
    widget.onChanged(value.dx, value.dy);
  }

  void release(PointerEvent event) {
    if (!mounted || pointer != event.pointer) return;
    setState(() {
      pointer = null;
      origin = null;
      value = Offset.zero;
    });
    if (clicking) widget.onClickChanged?.call(false);
    clicking = false;
    lastUp = DateTime.now();
    widget.onChanged(0, 0);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      final size = constraints.biggest;
      final offset = origin == null
          ? Offset.zero
          : origin! - Offset(size.width / 2, size.height / 2);
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (pointer != null) return;
          pointer = event.pointer;
          // Eden's default relative-centre option puts neutral under the finger.
          origin = widget.relativeCenter
              ? event.localPosition
              : Offset(size.width / 2, size.height / 2);
          final now = DateTime.now();
          if (widget.strato &&
              lastUp != null &&
              lastDown != null &&
              lastUp!.difference(lastDown!).inMilliseconds < 500 &&
              now.difference(lastUp!).inMilliseconds < 500) {
            clicking = true;
            widget.onClickChanged?.call(true);
          }
          lastDown = now;
          update(event, size);
        },
        onPointerMove: (event) => update(event, size),
        onPointerUp: release,
        onPointerCancel: release,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Transform.translate(
                offset: offset,
                child: widget.strato
                    ? StratoArt(
                        'leftStick',
                        '',
                        alpha: widget.stratoAlpha,
                        backgroundColor: widget.backgroundColor,
                        textColor: widget.textColor,
                      )
                    : EdenArtwork(widget.range),
              ),
            ),
            Transform.translate(
              offset:
                  offset +
                  Offset(value.dx * size.width / 2, value.dy * size.height / 2),
              child: SizedBox(
                width: size.width * widget.innerScale,
                height: size.height * widget.innerScale,
                child: widget.strato
                    ? StratoArt(
                        'leftStick',
                        widget.knob.contains('right') ? 'R' : 'L',
                        alpha: widget.stratoAlpha,
                        backgroundColor: widget.backgroundColor,
                        textColor: widget.textColor,
                      )
                    : EdenArtwork(
                        pointer == null ? widget.knob : widget.pressedKnob,
                      ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class TouchDpad extends StatefulWidget {
  final void Function(int, int) onChanged;
  final bool citra, slide;
  const TouchDpad({
    super.key,
    required this.onChanged,
    this.citra = false,
    this.slide = true,
  });
  @override
  State<TouchDpad> createState() => _TouchDpadState();
}

class _TouchDpadState extends State<TouchDpad> {
  int? pointer;
  int x = 0, y = 0;
  void update(PointerEvent event, Size size) {
    if (!mounted || pointer != event.pointer) return;
    final dx = event.localPosition.dx / size.width * 2 - 1,
        dy = event.localPosition.dy / size.height * 2 - 1;
    setState(() {
      x = dx.abs() <= .5 ? 0 : dx.sign.toInt();
      y = dy.abs() <= .5 ? 0 : dy.sign.toInt();
    });
    widget.onChanged(x, y);
  }

  void release(PointerEvent event) {
    if (!mounted || pointer != event.pointer) return;
    setState(() {
      pointer = null;
      x = y = 0;
    });
    widget.onChanged(0, 0);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      final diagonal = x != 0 && y != 0;
      final turns = diagonal
          ? (y < 0 ? (x < 0 ? 0 : 1) : (x > 0 ? 2 : 3))
          : (y < 0
                ? 0
                : x > 0
                ? 1
                : y > 0
                ? 2
                : x < 0
                ? 3
                : 0);
      final name = x == 0 && y == 0
          ? 'dpad_standard'
          : diagonal
          ? 'dpad_standard_diagonal_depressed'
          : 'dpad_standard_cardinal_depressed';
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (pointer != null) return;
          pointer = event.pointer;
          update(event, constraints.biggest);
        },
        onPointerMove: (event) {
          if (widget.slide) update(event, constraints.biggest);
        },
        onPointerUp: release,
        onPointerCancel: release,
        child: RotatedBox(
          quarterTurns: turns,
          child: EdenArtwork(
            widget.citra
                ? const {
                    'dpad_standard': 'citra/dpad',
                    'dpad_standard_diagonal_depressed':
                        'citra/dpad_pressed_two_directions',
                    'dpad_standard_cardinal_depressed':
                        'citra/dpad_pressed_one_direction',
                  }[name]!
                : name,
          ),
        ),
      );
    },
  );
}

class _EdenGrid extends CustomPainter {
  final double step, density;
  const _EdenGrid(this.step, this.density);
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = const Color(0x3cffffff)
      ..strokeWidth = 1 / density;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
    }
  }

  @override
  bool shouldRepaint(covariant _EdenGrid old) =>
      old.step != step || old.density != density;
}
