import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/services.dart';

import 'controller_controls.dart' show controllerChannel;
import 'controller_model.dart' show ReportPump;
import 'keyboard_model.dart';

enum KeyboardLayer { function, media }

class KeyboardDeck extends StatefulWidget {
  final bool connected;
  final int session;
  final int sentCount;
  const KeyboardDeck({
    super.key,
    required this.connected,
    required this.session,
    this.sentCount = 0,
  });
  @override
  State<KeyboardDeck> createState() => KeyboardDeckState();
}

class KeyboardDeckState extends State<KeyboardDeck> {
  final held = KeyboardHeld();
  final text = TextEditingController();
  final typingFocus = FocusNode();
  final hardwareFocus = FocusNode();
  late ReportPump reports;
  Timer? heartbeat;
  Future<void> edits = Future.value();
  String error = '';
  // A nonprinting anchor gives the phone IME something to delete when the
  // remote document has text but this local input sink has no history.
  static const typingAnchor = '\u200b';
  bool typing = false, hardware = false, clearing = false;
  KeyboardLayer layer = KeyboardLayer.function;
  int generation = 0, keyGeneration = 0;
  @override
  void initState() {
    super.initState();
    makePump();
    held.addListener(changed);
    text.addListener(edited);
    heartbeat = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (widget.connected && held.any) changed();
    });
  }

  void makePump() {
    final epoch = widget.session;
    reports = ReportPump(
      (frame) async {
        await controllerChannel.invokeMethod('keyboardState', {
          'session': epoch,
          'bytes': Uint8List.sublistView(frame, 0, 8),
          'consumer': frame[8] | frame[9] << 8,
        });
      },
      (e) {
        if (!mounted) return;
        releaseAll();
        setState(
          () => error = e is PlatformException ? e.message ?? e.code : '$e',
        );
      },
    );
  }

  @override
  void didUpdateWidget(KeyboardDeck old) {
    super.didUpdateWidget(old);
    if (old.session != widget.session || old.connected != widget.connected) {
      resetLocal();
      makePump();
    }
  }

  void resetLocal() {
    clearing = true;
    reports.close();
    generation++;
    keyGeneration++;
    held.clear();
    typing = false;
    hardware = false;
    text.clear();
    typingFocus.unfocus();
    hardwareFocus.unfocus();
    clearing = false;
  }

  void releaseAll() {
    final session = widget.session;
    resetLocal();
    if (widget.connected)
      controllerChannel
          .invokeMethod('keyboardRelease', {'session': session})
          .catchError((_) {});
    makePump();
    if (mounted) setState(() {});
  }

  void changed() {
    if (clearing || !widget.connected) return;
    final p = Uint8List(10)..setAll(0, held.packet);
    p[8] = held.consumer & 255;
    p[9] = held.consumer >> 8;
    reports.add(p);
  }

  void edited() {
    if (clearing || !typing || hardware || !widget.connected) return;
    if (text.value.composing.isValid && !text.value.composing.isCollapsed)
      return;
    final after = text.text;
    if (after == typingAnchor) return;
    final delta = (
      deletes: after.isEmpty ? 1 : 0,
      text: after.startsWith(typingAnchor) ? after.substring(1) : after,
    );
    final modifiers = held.modifiers;
    if (!supportedText(delta.text) || delta.text.length > 1024) {
      setState(
        () => error = 'Use English (US) letters, numbers and punctuation (up to 1,024 characters at a time).',
      );
      resetTypingBuffer();
      return;
    }
    resetTypingBuffer();
    final token = generation, session = widget.session;
    edits = edits.then((_) async {
      if (!mounted || token != generation || !typing || !widget.connected)
        return;
      try {
        await controllerChannel.invokeMethod('edit', {
          'deletes': delta.deletes,
          'text': delta.text,
          'modifiers': modifiers,
          'session': session,
        });
      } catch (e) {
        if (mounted && token == generation) {
          releaseAll();
          setState(() => error = 'Typing paused: $e');
        }
      }
    });
  }

  void resetTypingBuffer() {
    clearing = true;
    text.value = const TextEditingValue(
      text: typingAnchor,
      selection: TextSelection.collapsed(offset: 1),
    );
    clearing = false;
  }

  void startTyping({bool physical = false}) {
    if (!widget.connected) return;
    setState(() {
      typing = true;
      hardware = physical;
      error = '';
      if (!physical) resetTypingBuffer();
    });
    // The field must be enabled and attached before requesting the IME.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !typing || hardware != physical) return;
      (physical ? hardwareFocus : typingFocus).requestFocus();
    });
  }

  KeyEventResult physicalKey(FocusNode node, KeyEvent event) {
    if (!hardware || !typing || !widget.connected)
      return KeyEventResult.ignored;
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    final usb = event.physicalKey.usbHidUsage;
    if (usb >> 16 != 7) return KeyEventResult.ignored;
    final key = usb & 0xffff, owner = 'physical-$usb';
    if (event is KeyUpEvent) {
      held.release(owner);
    } else if (key >= 224 && key <= 231) {
      held.press(owner, KeyboardStroke(modifiers: 1 << (key - 224)));
    } else if (key >= 4 && key <= 115) {
      held.press(owner, KeyboardStroke(usage: key));
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    heartbeat?.cancel();
    reports.close();
    held.removeListener(changed);
    if (widget.connected)
      controllerChannel
          .invokeMethod('keyboardRelease', {'session': widget.session})
          .catchError((_) {});
    held.dispose();
    text.dispose();
    typingFocus.dispose();
    hardwareFocus.dispose();
    super.dispose();
  }

  Widget key(
    String label,
    KeyboardStroke stroke, {
    IconData? icon,
    String? id,
  }) {
    final token = keyGeneration;
    return HoldKey(
      key: ValueKey('key-${id ?? label}'),
      label: label,
      icon: icon,
      enabled: widget.connected,
      resetToken: token,
      onPress: (owner) {
        // Disarm takes effect immediately, including before the next UI frame.
        if (token == keyGeneration && widget.connected)
          held.press(owner, stroke);
      },
      onRelease: held.release,
    );
  }

  Widget usage(String label, int code, {int modifiers = 0, String? id}) => key(
    label,
    KeyboardStroke(usage: code, modifiers: modifiers),
    id: id,
  );
  Widget grid(List<Widget> keys, {int? columns}) => LayoutBuilder(
    builder: (_, c) {
      final count = columns ?? (c.maxWidth / 105).floor().clamp(3, 8);
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final k in keys)
            SizedBox(
              width: (c.maxWidth - 8 * (count - 1)) / count,
              height: 52,
              child: k,
            ),
        ],
      );
    },
  );
  Widget section(String title, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 12, top: 8),
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      ),
      child,
      const SizedBox(height: 12),
    ],
  );

  Widget navigation() => LayoutBuilder(
    builder: (_, c) {
      final unit = ((c.maxWidth - 16) / 6).clamp(16.0, 76.0);
      Widget cell(String label, int code) =>
          SizedBox(width: unit, height: 44, child: usage(label, code));
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SizedBox(
            width: unit * 3,
            height: 132,
            child: Stack(
              children: [
                Positioned(left: unit, top: 0, child: cell('↑', 82)),
                Positioned(left: 0, top: 44, child: cell('←', 80)),
                Positioned(left: unit * 2, top: 44, child: cell('→', 79)),
                Positioned(left: unit, top: 88, child: cell('↓', 81)),
              ],
            ),
          ),
          SizedBox(
            width: unit * 3,
            height: 132,
            child: Stack(
              children: [
                Positioned(left: unit, top: 0, child: cell('Backspace', 42)),
                Positioned(left: 0, top: 44, child: cell('Tab', 43)),
                Positioned(left: unit * 2, top: 44, child: cell('Enter', 40)),
                Positioned(left: unit, top: 88, child: cell('Esc', 41)),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget keyBank() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<KeyboardLayer>(
        key: const ValueKey('keyboard-layers'),
        segments: const [
          ButtonSegment(
            value: KeyboardLayer.function,
            label: Text('Function keys'),
            icon: Icon(Icons.keyboard_alt_outlined),
          ),
          ButtonSegment(
            value: KeyboardLayer.media,
            label: Text('Device controls'),
            icon: Icon(Icons.volume_up_outlined),
          ),
        ],
        selected: {layer},
        onSelectionChanged: (selection) {
          if (selection.first == layer) return;
          held.clear();
          setState(() {
            keyGeneration++;
            layer = selection.first;
          });
        },
      ),
      const SizedBox(height: 16),
      if (layer == KeyboardLayer.function)
        LayoutBuilder(
          builder: (_, constraints) => grid([
            for (var i = 1; i <= 12; i++) usage('F$i', 57 + i),
          ], columns: constraints.maxWidth < 500 ? 4 : 6),
        )
      else ...[
        grid([
          key(
            'Mute',
            const KeyboardStroke(consumer: 1),
            icon: Icons.volume_off,
          ),
          key(
            'Volume −',
            const KeyboardStroke(consumer: 2),
            icon: Icons.volume_down,
          ),
          key(
            'Volume +',
            const KeyboardStroke(consumer: 4),
            icon: Icons.volume_up,
          ),
          key(
            'Browser home',
            const KeyboardStroke(consumer: 256),
            icon: Icons.home_outlined,
          ),
          key(
            'Previous',
            const KeyboardStroke(consumer: 8),
            icon: Icons.skip_previous,
          ),
          key(
            'Play / pause',
            const KeyboardStroke(consumer: 16),
            icon: Icons.play_circle_outline,
          ),
          key(
            'Next',
            const KeyboardStroke(consumer: 32),
            icon: Icons.skip_next,
          ),
          key(
            'Back',
            const KeyboardStroke(consumer: 64),
            icon: Icons.arrow_back,
          ),
          key(
            'Lock',
            const KeyboardStroke(usage: 15, modifiers: 8),
            icon: Icons.lock_outline,
          ),
          key(
            'Recent apps',
            const KeyboardStroke(usage: 43, modifiers: 8),
            icon: Icons.view_carousel_outlined,
          ),
          key(
            'Device home',
            const KeyboardStroke(usage: 7, modifiers: 8),
            icon: Icons.desktop_windows_outlined,
          ),
          key(
            'Search',
            const KeyboardStroke(consumer: 128),
            icon: Icons.search,
          ),
          usage('Print screen', 70),
          key(
            'Calculator',
            const KeyboardStroke(consumer: 512),
            icon: Icons.calculate_outlined,
          ),
          key(
            'Brightness −',
            const KeyboardStroke(consumer: 8192),
            icon: Icons.brightness_low_outlined,
          ),
          key(
            'Brightness +',
            const KeyboardStroke(consumer: 16384),
            icon: Icons.brightness_high_outlined,
          ),
        ], columns: 3),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Focus(
        focusNode: hardwareFocus,
        onKeyEvent: physicalKey,
        onFocusChange: (focused) {
          if (!focused && hardware && typing) releaseAll();
        },
        child: TextFieldTapRegion(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Typing test',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                '${widget.sentCount} key presses submitted to Bluetooth. Confirm the text on the receiving device.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: !widget.connected
                        ? null
                        : typing
                        ? releaseAll
                        : () => startTyping(physical: Platform.isWindows),
                    icon: const Icon(Icons.keyboard),
                    label: Text(
                      typing
                          ? 'Pause typing'
                          : Platform.isAndroid
                          ? 'Open keyboard'
                          : 'Use PC keyboard',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (hardware)
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Physical keyboard captured · press keys normally',
                  ),
                ),
              TextField(
                controller: text,
                focusNode: typingFocus,
                enabled: widget.connected && typing && !hardware,
                // Composing input is transient too. The IME can complete a
                // word, but the controller never displays a local transcript.
                style: const TextStyle(
                  color: Colors.transparent,
                  decorationColor: Colors.transparent,
                ),
                showCursor: false,
                enableInteractiveSelection: false,
                enableIMEPersonalizedLearning: false,
                minLines: 2,
                maxLines: 4,
                autocorrect: false,
                enableSuggestions: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(
                  labelText: 'Type here',
                  hintText: 'Your text appears on the receiving device.',
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                key: const ValueKey('deck-modifiers'),
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in const [
                    (1, 'Ctrl'),
                    (2, 'Shift'),
                    (8, 'Windows'),
                    (4, 'Alt'),
                  ])
                    SizedBox(
                      width: item.$2 == 'Windows' ? 80 : 58,
                      height: 36,
                      child: key(item.$2, KeyboardStroke(modifiers: item.$1)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              navigation(),
              const SizedBox(height: 12),
              keyBank(),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Each pointer owns its key until release/cancel; no tap locks or focus changes.
class HoldKey extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool enabled;
  final int resetToken;
  final ValueChanged<Object> onPress, onRelease;
  const HoldKey({
    super.key,
    required this.label,
    this.icon,
    required this.enabled,
    this.resetToken = 0,
    required this.onPress,
    required this.onRelease,
  });
  @override
  State<HoldKey> createState() => _HoldKeyState();
}

class _HoldKeyState extends State<HoldKey> {
  static const holdDelay = Duration(milliseconds: 160);
  static const tapDuration = Duration(milliseconds: 40);
  final owners = <int, Object>{};
  final origins = <int, Offset>{};
  final timers = <int, Timer>{};
  final pressed = <int>{};
  ScrollPosition? scroll;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (next == scroll) return;
    scroll = next;
  }

  void down(PointerDownEvent e) {
    if (!widget.enabled ||
        owners.containsKey(e.pointer) ||
        scroll?.isScrollingNotifier.value == true)
      return;
    owners[e.pointer] = Object();
    origins[e.pointer] = e.position;
    timers[e.pointer] = Timer(holdDelay, () => press(e.pointer));
    setState(() {});
  }

  void press(int pointer) {
    final owner = owners[pointer];
    if (!mounted || !widget.enabled || owner == null || !pressed.add(pointer))
      return;
    widget.onPress(owner);
    setState(() {});
  }

  void move(PointerMoveEvent e) {
    final origin = origins[e.pointer];
    if (origin != null && (e.position - origin).distance > kTouchSlop)
      cancel(e.pointer);
  }

  void up(PointerUpEvent e) {
    if (!origins.containsKey(e.pointer)) return;
    origins.remove(e.pointer);
    timers.remove(e.pointer)?.cancel();
    if (pressed.contains(e.pointer)) {
      cancel(e.pointer);
    } else {
      // A tap commits only after pointer-up. A page drag never sends a press.
      press(e.pointer);
      timers[e.pointer] = Timer(tapDuration, () => cancel(e.pointer));
    }
  }

  void cancel(int pointer, {bool rebuild = true}) {
    origins.remove(pointer);
    timers.remove(pointer)?.cancel();
    final owner = owners.remove(pointer);
    if (pressed.remove(pointer) && owner != null) widget.onRelease(owner);
    if (mounted && rebuild) setState(() {});
  }

  void cancelAll({bool rebuild = true}) {
    for (final pointer in owners.keys.toList()) {
      cancel(pointer, rebuild: false);
    }
    if (mounted && rebuild) setState(() {});
  }

  @override
  void didUpdateWidget(HoldKey old) {
    super.didUpdateWidget(old);
    if ((old.enabled && !widget.enabled) ||
        old.resetToken != widget.resetToken) {
      cancelAll(rebuild: false);
    }
  }

  @override
  void dispose() {
    cancelAll(rebuild: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    enabled: widget.enabled,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: down,
      onPointerUp: up,
      onPointerMove: move,
      onPointerCancel: (event) => cancel(event.pointer),
      // Join the gesture arena so a page scroll can cancel a pending touch.
      // Hold ownership remains per pointer, including simultaneous modifiers.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 65),
          decoration: BoxDecoration(
            color: owners.isNotEmpty
                ? Theme.of(context).colorScheme.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: owners.isNotEmpty
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outline,
            ),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Opacity(
            opacity: widget.enabled ? 1 : .35,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.icon != null)
                  Icon(
                    widget.icon,
                    color: Theme.of(context).colorScheme.primary,
                    size: 18,
                  ),
                if (widget.icon != null) const SizedBox(height: 3),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: widget.icon == null ? 14 : 11,
                        fontFamilyFallback: const ['ControllerSymbols'],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
