// SPDX-License-Identifier: GPL-3.0-or-later
// Full-canvas Flutter editor following the Skyline/Strato on-screen editor flow.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'control_options.dart';
import 'controller_model.dart';
import 'layout_modes.dart';
import 'eden_controls.dart';

const _channel = MethodChannel('dev.aditusan.devicecontroller/control');

class LayoutEditorScreen extends StatefulWidget {
  final ControllerProfile profile;
  final bool managesFullscreen;
  final Future<void> Function(ControllerProfile)? onSave;
  const LayoutEditorScreen({
    super.key,
    required this.profile,
    this.managesFullscreen = true,
    this.onSave,
  });
  @override
  State<LayoutEditorScreen> createState() => _LayoutEditorScreenState();
}

class _LayoutEditorScreenState extends State<LayoutEditorScreen> {
  late final draft = widget.profile.copy();
  final selected = <String>{};
  late final localInput = ControllerInput(draft);
  Offset? panel;
  bool expanded = true, saving = false, closing = false;
  String error = '';
  @override
  void initState() {
    super.initState();
    localInput.addListener(redraw);
    selected.addAll(modePositions(draft.style, true).keys);
    if (widget.managesFullscreen)
      _channel
          .invokeMethod('setControllerFullscreen', {'enabled': true})
          .catchError((_) {});
  }

  void redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    localInput.removeListener(redraw);
    localInput.dispose();
    if (widget.managesFullscreen)
      _channel
          .invokeMethod('setControllerFullscreen', {'enabled': false})
          .catchError((_) {});
    super.dispose();
  }

  Map<String, ControlPlacement> current(Size s) =>
      s.width > s.height ? draft.landscape : draft.portrait;
  void choose(String id) => setState(
    () => selected
      ..clear()
      ..add(id),
  );
  void update(Size size, void Function(ControlPlacement) change) => setState(
    () {
      for (final id in selected) {
        change(current(size)[id]!);
        if (draft.style != 'Strato') {
          // Enabled and individual scale are shared by Eden/Citra orientations.
          final a = current(size)[id]!,
              b = (size.width > size.height
                  ? draft.portrait
                  : draft.landscape)[id]!;
          b.scale = a.scale;
          b.visible = a.visible;
        }
      }
    },
  );
  void move(String id, Offset delta, Size size) {
    if (!selected.contains(id)) {
      selected
        ..clear()
        ..add(id);
    }
    final ySize = draft.style == 'Strato' && size.width > size.height
        ? size.width / stratoAspect
        : size.height;
    setState(() {
      final controls = current(size);
      var dx = delta.dx / size.width, dy = delta.dy / ySize;
      // Group movement keeps spacing, including at the screen edges.
      final minX = selected.map((id) => controls[id]!.x).reduce(math.min);
      final maxX = selected.map((id) => controls[id]!.x).reduce(math.max);
      final minY = selected.map((id) => controls[id]!.y).reduce(math.min);
      final maxY = selected.map((id) => controls[id]!.y).reduce(math.max);
      dx = dx.clamp(-minX, 1 - maxX);
      dy = dy.clamp(-minY, 1 - maxY);
      for (final key in selected) {
        final p = controls[key]!;
        p.x += dx;
        p.y += dy;
        if (draft.snapToGrid) {
          final step = draft.style == 'Strato'
              ? 8.0
              : draft.gridSize / View.of(context).devicePixelRatio;
          p.x = (p.x * size.width / step).round() * step / size.width;
          p.y = (p.y * ySize / step).round() * step / ySize;
          p.x = p.x.clamp(0, 1);
          p.y = p.y.clamp(0, 1);
        }
      }
    });
  }

  Future<void> save(Size size) async {
    if (saving) return;
    setState(() => saving = true);
    if (draft.style == 'Strato' && size.width < size.height)
      draft.portraitConfigured = true;
    try {
      await widget.onSave?.call(draft.copy());
      if (mounted) {
        closing = true;
        Navigator.pop(context, draft);
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> cancel() async {
    if (saving) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Discard layout changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      closing = true;
      Navigator.pop(context);
    }
  }

  Future<void> colors(Size size) async {
    final first = current(size)[selected.first]!;
    var body = first.backgroundColor, text = first.textColor;
    const palette = [
      0xff888888,
      0xff000000,
      0xffffffff,
      0xffe6ff00,
      0xffb400e6,
      0xffff3c28,
      0xffe10f00,
      0xff0ab9e6,
      0xff4655f5,
      0xff1edc00,
    ];
    final apply = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, refresh) => AlertDialog(
          title: const Text('Button colors'),
          content: SizedBox(
            width: 300,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final entry in ['Background', 'Text']) ...[
                    Text(entry),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final color in palette)
                          GestureDetector(
                            onTap: () => refresh(() {
                              if (entry == 'Background')
                                body = color;
                              else
                                text = color;
                            }),
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: Color(color),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color:
                                      (entry == 'Background' ? body : text) ==
                                          color
                                      ? Theme.of(c).colorScheme.primary
                                      : Colors.grey,
                                  width: 3,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (apply == true && mounted)
      update(size, (p) {
        p.backgroundColor = body;
        p.textColor = text;
      });
  }

  Future<void> reset(Size size) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reset selected controls?'),
        content: const Text(
          'Restore their positions, size, visibility and appearance.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final defaults = defaultLayout(size.width > size.height, draft.style);
    setState(() {
      for (final id in selected) {
        current(size)[id] = defaults[id]!;
        final other = size.width > size.height
            ? draft.portrait
            : draft.landscape;
        other[id]!.scale = defaults[id]!.scale;
        other[id]!.visible = defaults[id]!.visible;
      }
    });
  }

  Widget slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> changed, {
    int? divisions,
    String? display,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label), Text(display ?? value.toStringAsFixed(1))],
      ),
      Slider(
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: divisions,
        onChanged: saving ? null : changed,
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final size = c.biggest,
          layout = current(size),
          primary = Theme.of(context).colorScheme;
      final allowed = modePositions(
        draft.style,
        size.width > size.height,
      ).keys.toSet();
      selected.removeWhere((id) => !allowed.contains(id));
      if (selected.isEmpty) selected.add(allowed.first);
      final p = layout[selected.first]!;
      final cardWidth = math.min(390.0, size.width - 24),
          cardHeight = math.min(340.0, size.height - 70);
      panel = Offset(
        (panel?.dx ?? (size.width - cardWidth) / 2).clamp(
          0,
          size.width - cardWidth,
        ),
        (panel?.dy ?? 48).clamp(0, math.max(0, size.height - cardHeight)),
      );
      final scale =
          selected.map((id) => layout[id]!.scale).reduce((a, b) => a + b) /
          selected.length;
      final opacity =
          selected.map((id) => layout[id]!.opacity).reduce((a, b) => a + b) /
          selected.length;
      bool? groupState(bool Function(ControlPlacement) test) {
        final flags = selected.map((id) => test(layout[id]!)).toList();
        return flags.every((v) => v)
            ? true
            : flags.every((v) => !v)
            ? false
            : null;
      }

      final enabledState = groupState((p) => p.visible),
          toggleState = groupState((p) => p.toggleMode);
      final all = selected.length == allowed.length;
      final stick = selected.length == 1 && selected.first.endsWith('Stick');
      return controllerCanvasSurface(
        PopScope(
          canPop: closing,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) cancel();
          },
          child: Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              fit: StackFit.expand,
              children: [
                ControllerCanvas(
                  profile: draft,
                  editing: expanded,
                  input: localInput,
                  key: ValueKey(expanded),
                  selectedControls: selected,
                  onSelect: choose,
                  onMove: move,
                  onChanged: () => setState(() {}),
                ),
                Positioned(
                  top: 0,
                  right: 8,
                  child: SafeArea(
                    bottom: false,
                    left: false,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (draft.style == 'Strato' && size.width < size.height)
                          const Text(
                            'Custom portrait layout',
                            style: TextStyle(color: Colors.white),
                          ),
                        IconButton(
                          tooltip: 'Save layout',
                          onPressed: saving ? null : () => save(size),
                          icon: const Icon(Icons.check, color: Colors.white),
                        ),
                        IconButton(
                          tooltip: 'Cancel editing',
                          onPressed: saving ? null : cancel,
                          icon: const Icon(Icons.close, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!expanded)
                  Positioned(
                    top: 48,
                    right: 12,
                    child: FloatingActionButton.small(
                      tooltip: 'Show editor panel',
                      onPressed: () {
                        localInput.clear();
                        setState(() => expanded = true);
                      },
                      child: const Icon(Icons.tune),
                    ),
                  ),
                if (expanded)
                  Positioned(
                    left: panel!.dx,
                    top: panel!.dy,
                    width: cardWidth,
                    height: cardHeight,
                    child: Material(
                      color: primary.primaryContainer.withValues(alpha: .95),
                      borderRadius: BorderRadius.circular(24),
                      clipBehavior: Clip.antiAlias,
                      elevation: 6,
                      child: Column(
                        children: [
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (e) =>
                                setState(() => panel = panel! + e.delta),
                            child: SizedBox(
                              height: 24,
                              child: Row(
                                children: [
                                  const Spacer(),
                                  Container(
                                    width: 42,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: primary.onPrimaryContainer
                                          .withValues(alpha: .5),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    tooltip: 'Collapse editor panel',
                                    padding: EdgeInsets.zero,
                                    onPressed: () {
                                      localInput.clear();
                                      setState(() => expanded = false);
                                    },
                                    icon: const Icon(Icons.close, size: 20),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Current Button: ${all
                                              ? 'All'
                                              : selected.length > 1
                                              ? '${selected.length} controls'
                                              : draft.label(selected.first)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => setState(
                                          () => selected
                                            ..clear()
                                            ..addAll(allowed),
                                        ),
                                        child: const Text('Select All'),
                                      ),
                                    ],
                                  ),
                                  ControlCheckbox(
                                    contentPadding: EdgeInsets.zero,
                                    leading: true,
                                    dense: true,
                                    visualDensity: const VisualDensity(
                                      vertical: -4,
                                    ),
                                    title: const Text('Enabled'),
                                    tristate: true,
                                    value: enabledState,
                                    onChanged: (v) => update(
                                      size,
                                      (p) => p.visible = enabledState == null
                                          ? true
                                          : v ?? false,
                                    ),
                                  ),
                                  if (draft.style == 'Strato' && !stick)
                                    ControlCheckbox(
                                      contentPadding: EdgeInsets.zero,
                                      leading: true,
                                      dense: true,
                                      visualDensity: const VisualDensity(
                                        vertical: -4,
                                      ),
                                      title: const Text('Toggle Mode'),
                                      tristate: true,
                                      value: toggleState,
                                      onChanged: (v) => update(
                                        size,
                                        (p) =>
                                            p.toggleMode = toggleState == null
                                            ? true
                                            : v ?? false,
                                      ),
                                    ),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          children: [
                                            if (draft.style == 'Strato')
                                              slider(
                                                'Scale',
                                                ((scale - .5) / 2 * 100),
                                                0,
                                                100,
                                                (v) => update(
                                                  size,
                                                  (p) => p.scale =
                                                      .5 + v / 100 * 2,
                                                ),
                                                divisions: 100,
                                                display:
                                                    '${((scale - .5) / 2 * 100).round()}%',
                                              )
                                            else if (draft.style == 'Citra')
                                              slider(
                                                'Scale',
                                                draft.overlayScale + 50,
                                                50,
                                                200,
                                                (v) => setState(
                                                  () => draft.overlayScale =
                                                      v - 50,
                                                ),
                                                divisions: 150,
                                                display:
                                                    '${(draft.overlayScale + 50).round()}%',
                                              )
                                            else
                                              slider(
                                                'Scale',
                                                p.scale,
                                                .5,
                                                4,
                                                (v) => update(
                                                  size,
                                                  (p) => p.scale = v,
                                                ),
                                                divisions: 35,
                                                display:
                                                    '${p.scale.toStringAsFixed(1)}×',
                                              ),
                                            if (draft.style == 'Strato')
                                              slider(
                                                'Opacity',
                                                opacity * 100,
                                                0,
                                                100,
                                                (v) => update(
                                                  size,
                                                  (p) => p.opacity =
                                                      (v / 100 * 255).floor() /
                                                      255,
                                                ),
                                                divisions: 100,
                                                display:
                                                    '${(opacity * 100).round()}%',
                                              )
                                            else if (draft.style == 'Eden')
                                              slider(
                                                'Opacity',
                                                draft.overlayOpacity * 100,
                                                0,
                                                100,
                                                (v) => setState(
                                                  () => draft.overlayOpacity =
                                                      v / 100,
                                                ),
                                                divisions: 100,
                                                display:
                                                    '${(draft.overlayOpacity * 100).round()}%',
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 120,
                                        child: Column(
                                          children: [
                                            IconButton.filledTonal(
                                              constraints:
                                                  const BoxConstraints.tightFor(
                                                    width: 38,
                                                    height: 38,
                                                  ),
                                              padding: EdgeInsets.zero,
                                              tooltip: 'Move up',
                                              onPressed: () => move(
                                                selected.first,
                                                const Offset(0, -2),
                                                size,
                                              ),
                                              icon: const Icon(
                                                Icons.keyboard_arrow_up,
                                              ),
                                            ),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                IconButton.filledTonal(
                                                  constraints:
                                                      const BoxConstraints.tightFor(
                                                        width: 38,
                                                        height: 38,
                                                      ),
                                                  padding: EdgeInsets.zero,
                                                  tooltip: 'Move left',
                                                  onPressed: () => move(
                                                    selected.first,
                                                    const Offset(-2, 0),
                                                    size,
                                                  ),
                                                  icon: const Icon(
                                                    Icons.keyboard_arrow_left,
                                                  ),
                                                ),
                                                IconButton.filledTonal(
                                                  constraints:
                                                      const BoxConstraints.tightFor(
                                                        width: 38,
                                                        height: 38,
                                                      ),
                                                  padding: EdgeInsets.zero,
                                                  tooltip: 'Move right',
                                                  onPressed: () => move(
                                                    selected.first,
                                                    const Offset(2, 0),
                                                    size,
                                                  ),
                                                  icon: const Icon(
                                                    Icons.keyboard_arrow_right,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            IconButton.filledTonal(
                                              constraints:
                                                  const BoxConstraints.tightFor(
                                                    width: 38,
                                                    height: 38,
                                                  ),
                                              padding: EdgeInsets.zero,
                                              tooltip: 'Move down',
                                              onPressed: () => move(
                                                selected.first,
                                                const Offset(0, 2),
                                                size,
                                              ),
                                              icon: const Icon(
                                                Icons.keyboard_arrow_down,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      if (draft.style == 'Strato')
                                        IconButton.filledTonal(
                                          constraints:
                                              const BoxConstraints.tightFor(
                                                width: 38,
                                                height: 38,
                                              ),
                                          padding: EdgeInsets.zero,
                                          tooltip: 'Button colors',
                                          onPressed: () => colors(size),
                                          icon: const Icon(
                                            Icons.palette_outlined,
                                          ),
                                        ),
                                      const SizedBox(width: 8),
                                      IconButton.filledTonal(
                                        constraints:
                                            const BoxConstraints.tightFor(
                                              width: 38,
                                              height: 38,
                                            ),
                                        padding: EdgeInsets.zero,
                                        tooltip: 'Snap to grid',
                                        isSelected: draft.snapToGrid,
                                        onPressed: () => setState(
                                          () => draft.snapToGrid =
                                              !draft.snapToGrid,
                                        ),
                                        icon: Icon(
                                          draft.snapToGrid
                                              ? Icons.grid_off
                                              : Icons.grid_on,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton.filledTonal(
                                        constraints:
                                            const BoxConstraints.tightFor(
                                              width: 38,
                                              height: 38,
                                            ),
                                        padding: EdgeInsets.zero,
                                        tooltip: 'Reset selected controls',
                                        onPressed: () => reset(size),
                                        icon: const Icon(Icons.restart_alt),
                                      ),
                                    ],
                                  ),
                                  if (error.isNotEmpty)
                                    Text(
                                      error,
                                      style: TextStyle(color: primary.error),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
