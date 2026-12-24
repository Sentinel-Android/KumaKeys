import 'dart:async';

import 'package:device_controller/controller_controls.dart';
import 'package:device_controller/keyboard_deck.dart';
import 'package:device_controller/keyboard_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<MethodCall> calls;
  late GlobalKey<KeyboardDeckState> key;
  setUp(() {
    calls = [];
    key = GlobalKey<KeyboardDeckState>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, (call) async {
          calls.add(call);
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(controllerChannel, null),
  );
  Future<void> mount(WidgetTester t) async {
    t.view.physicalSize = const Size(432, 936);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: KeyboardDeck(key: key, connected: true, session: 7),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    key.currentState!.startTyping();
    await t.pumpAndSettle();
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  }

  Future<void> input(
    WidgetTester t,
    String text, {
    TextRange composing = TextRange.empty,
  }) async {
    t.testTextInput.updateEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
        composing: composing,
      ),
    );
    await t.pump();
    await key.currentState!.edits;
    await t.pump();
  }

  List<Map> edits() => calls
      .where((c) => c.method == 'edit')
      .map((c) => c.arguments as Map)
      .toList();

  testWidgets(
    'phone sends committed input, newline, paste and repeated backspace without local history',
    (t) async {
      await mount(t);
      final state = key.currentState!, focus = state.typingFocus;
      await input(t, '${KeyboardDeckState.typingAnchor}hello');
      expect(edits().single, {
        'text': 'hello',
        'deletes': 0,
        'modifiers': 0,
        'session': 7,
      });
      expect(state.text.text, KeyboardDeckState.typingAnchor);
      await input(t, '${KeyboardDeckState.typingAnchor} world\n');
      await input(t, 'pasted'); // Some IMEs replace the whole buffer.
      await input(t, '');
      await input(t, '');
      expect(edits().map((e) => e['text']), [
        'hello',
        ' world\n',
        'pasted',
        '',
        '',
      ]);
      expect(edits().map((e) => e['deletes']), [0, 0, 0, 1, 1]);
      expect(state.text.text, KeyboardDeckState.typingAnchor);
      expect(focus.hasFocus, true);
      expect(t.takeException(), isNull);
      await finish(t);
    },
  );

  testWidgets(
    'IME preedit waits for commit and successive inputs can exceed the old transcript limit',
    (t) async {
      await mount(t);
      const anchor = KeyboardDeckState.typingAnchor;
      await input(
        t,
        '${anchor}te',
        composing: const TextRange(start: 1, end: 3),
      );
      expect(edits(), isEmpty);
      await input(
        t,
        '${anchor}test',
        composing: const TextRange(start: 1, end: 5),
      );
      expect(edits(), isEmpty);
      await input(t, '${anchor}test');
      expect(edits().single['text'], 'test');
      expect(key.currentState!.text.text, anchor);
      final a = 'a' * 800, b = 'b' * 800;
      await input(t, '$anchor$a');
      await input(t, '$anchor$b');
      expect(edits().map((e) => e['text']), ['test', a, b]);
      expect(key.currentState!.error, isEmpty);
      expect(key.currentState!.text.text, anchor);
      await input(t, '${anchor}😀');
      expect(edits().length, 3);
      expect(key.currentState!.text.text, anchor);
      expect(key.currentState!.error, isNotEmpty);
      await finish(t);
    },
  );

  testWidgets(
    'clearing the local buffer preserves held modifiers and real backspace key events',
    (t) async {
      await mount(t);
      final state = key.currentState!;
      state.held.press('shift', const KeyboardStroke(modifiers: 2));
      await input(t, '${KeyboardDeckState.typingAnchor}a');
      expect(edits().single['modifiers'], 2);
      expect(state.held.modifiers, 2);
      await t.sendKeyEvent(LogicalKeyboardKey.backspace);
      await t.pump();
      await state.edits;
      expect(edits().last['deletes'], 1);
      expect(state.text.text, KeyboardDeckState.typingAnchor);
      state.held.release('shift');
      await finish(t);
    },
  );

  testWidgets(
    'pause cancels queued edits and reopening starts without old input',
    (t) async {
      await mount(t);
      final state = key.currentState!;
      final blocked = Completer<void>();
      state.edits = blocked.future;
      t.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'stale',
          selection: TextSelection.collapsed(offset: 5),
        ),
      );
      await t.pump();
      state.releaseAll();
      blocked.complete();
      await state.edits;
      expect(edits(), isEmpty);
      expect(state.text.text, isEmpty);
      state.startTyping();
      await t.pumpAndSettle();
      await input(t, 'fresh');
      expect(edits().single['text'], 'fresh');
      expect(edits().single['deletes'], 0);
      await finish(t);
    },
  );
}
