// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop binding/profile flow adapted from Eden ConfigureInputPlayer.
// Copyright 2026 Eden Emulator Project; older Citra/yuzu notices retained
// in third_party/eden_desktop. See THIRD_PARTY_NOTICES.md.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller_controls.dart' show controllerChannel;
import 'pc_gamepad_model.dart';
import 'pc_gamepad_session.dart';

class PcGamepadPanel extends StatefulWidget {
  final bool connected, selected;
  final VoidCallback onEnter;
  const PcGamepadPanel({
    super.key,
    required this.connected,
    required this.selected,
    required this.onEnter,
  });
  @override
  State<PcGamepadPanel> createState() => _PcGamepadPanelState();
}

class _PcGamepadPanelState extends State<PcGamepadPanel>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin<PcGamepadPanel> {
  PcGamepadStore store = PcGamepadStore.defaults();
  late final PcGamepadSession session;
  final focus = FocusNode(debugLabel: 'PC gamepad keyboard input');
  bool loading = true, saving = false, storageFailed = false, foreground = true;
  String error = '';
  Map<String, int> draft = {};
  String? captureAction;
  Timer? captureTimer;
  int profileRevision = 0;
  String mappingHint =
      'Click a binding and press a key. Escape cancels; right-click clears it.';
  @override
  bool get wantKeepAlive => true;
  bool get dirty => !mapEquals(draft, store.selected.bindings);
  bool get editable =>
      !loading &&
      !saving &&
      !storageFailed &&
      !session.active &&
      !session.busy &&
      captureAction == null;
  @override
  void initState() {
    super.initState();
    session = PcGamepadSession(
      (m, a) => controllerChannel.invokeMethod<dynamic>(m, a),
    )..addListener(changed);
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  void changed() {
    if (mounted) setState(() {});
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final text = await controllerChannel.invokeMethod<String>(
        'loadPcGamepadProfiles',
      );
      late PcGamepadStore next;
      if (text == null || text.isEmpty) {
        final old = await controllerChannel.invokeMethod<String>(
          'loadProfiles',
        );
        next = PcGamepadStore.fromLegacy(old ?? '');
        await controllerChannel.invokeMethod('savePcGamepadProfiles', {
          'json': next.encode(),
        });
      } else {
        next = PcGamepadStore.decode(text);
      }
      if (mounted)
        setState(() {
          store = next;
          draft = Map.of(next.selected.bindings);
          storageFailed = false;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          storageFailed = true;
          error = 'Could not load gamepad profiles: ${pcGamepadError(e)}';
        });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<bool> commit(void Function(PcGamepadStore) edit) async {
    if (!editable) return false;
    final next = PcGamepadStore.decode(store.encode());
    edit(next);
    setState(() {
      saving = true;
      error = '';
    });
    try {
      await controllerChannel.invokeMethod('savePcGamepadProfiles', {
        'json': next.encode(),
      });
      if (mounted)
        setState(() {
          final changed = store.selectedId != next.selectedId;
          store = next;
          if (changed) draft = Map.of(next.selected.bindings);
        });
      return true;
    } catch (e) {
      if (mounted)
        setState(
          () => error = 'Could not save gamepad profiles: ${pcGamepadError(e)}',
        );
      return false;
    } finally {
      if (mounted)
        setState(() {
          saving = false;
          profileRevision++;
        });
    }
  }

  Future<void> nameProfile({bool rename = false}) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _ProfileNameDialog(
        rename: rename,
        initial: rename ? store.selected.name : 'New profile',
        usedNames: store.profiles
            .where((p) => !rename || p.id != store.selectedId)
            .map((p) => p.name.toLowerCase())
            .toSet(),
      ),
    );
    if (result != null && mounted)
      await commit((next) {
        if (rename) {
          next.selected.name = result;
        } else {
          final p = PcGamepadProfile(name: result, bindings: Map.of(draft));
          next.profiles.add(p);
          next.selectedId = p.id;
        }
      });
  }

  Future<bool> confirm(String title, String detail, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> delete() async {
    if (await confirm(
          'Delete profile?',
          'Delete “${store.selected.name}” and its keyboard mappings?',
          'Delete',
        ) &&
        mounted)
      await commit((n) {
        n.profiles.removeWhere((p) => p.id == n.selectedId);
        n.selectedId = n.profiles.first.id;
      });
  }

  Future<void> saveMappings() async {
    await commit((n) {
      n.selected.bindings
        ..clear()
        ..addAll(draft);
    });
  }

  Future<void> selectProfile(String id) async {
    if (dirty) {
      final answer = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Save profile changes?'),
          content: Text(
            'Save the changed mappings for “${store.selected.name}” before switching profiles?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, 'cancel'),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, 'discard'),
              child: const Text('Discard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, 'save'),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (answer == 'save') {
        await saveMappings();
        if (!mounted) return;
        if (dirty) {
          setState(() => profileRevision++);
          return;
        }
      } else if (answer != 'discard') {
        setState(() => profileRevision++);
        return;
      }
    }
    await commit((n) => n.selectedId = id);
  }

  Future<void> reset() async {
    if (await confirm(
          'Reset mappings?',
          'Restore Eden’s keyboard defaults for “${store.selected.name}”?',
          'Reset',
        ) &&
        mounted)
      setState(() => draft = Map.of(edenPcKeyboardBindings));
  }

  String actionName(String a) {
    for (final g in pcMappingGroups.entries) {
      if (g.value.containsKey(a)) return '${g.key} · ${g.value[a]}';
    }
    return a;
  }

  void cancelCapture([String? hint]) {
    captureTimer?.cancel();
    if (mounted)
      setState(() {
        captureAction = null;
        if (hint != null) mappingHint = hint;
      });
  }

  void map(String a) {
    if (!editable) return;
    setState(() {
      captureAction = a;
      mappingHint =
          'Press a keyboard key for ${actionName(a)}. Escape cancels.';
    });
    focus.requestFocus();
    captureTimer = Timer(
      const Duration(seconds: 4),
      () => cancelCapture('Mapping timed out; the previous binding was kept.'),
    );
  }

  Future<void> bindingMenu(String a, Offset point) async {
    if (!editable) return;
    final r = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(point.dx, point.dy, 1, 1),
        Offset.zero & MediaQuery.sizeOf(context),
      ),
      items: const [PopupMenuItem(value: 'clear', child: Text('Clear'))],
    );
    if (r == 'clear' && mounted) setState(() => draft[a] = 0);
  }

  Future<void> testControls() => start(test: true);

  Future<void> start({bool test = false}) async {
    if (!editable ||
        (!test && !widget.connected) ||
        !widget.selected ||
        !foreground)
      return;
    if (HardwareKeyboard.instance.physicalKeysPressed.isNotEmpty) {
      setState(
        () => error = 'Release keyboard keys before starting the gamepad.',
      );
      return;
    }
    widget.onEnter();
    setState(() => error = '');
    await session.start(
      PcGamepadProfile(name: store.selected.name, bindings: Map.of(draft)),
      test: test,
    );
    if (mounted &&
        session.active &&
        widget.selected &&
        (test || widget.connected) &&
        foreground) {
      focus.requestFocus();
    } else if (session.active || session.starting) {
      session.stop();
    }
  }

  @override
  void didUpdateWidget(PcGamepadPanel old) {
    super.didUpdateWidget(old);
    if (!widget.selected && captureAction != null) cancelCapture();
    if ((!widget.selected || (!widget.connected && !session.testing)) &&
        (session.active || session.starting))
      session.stop(
        widget.connected
            ? 'Gamepad paused after switching tabs.'
            : 'Receiver disconnected.',
      );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    foreground = s == AppLifecycleState.resumed;
    if (!foreground && captureAction != null) cancelCapture();
    if (!foreground && (session.active || session.starting))
      session.stop('Gamepad paused because the app lost focus.');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    captureTimer?.cancel();
    session.removeListener(changed);
    session.dispose();
    focus.dispose();
    super.dispose();
  }

  Widget mappings(String title, Map<String, String> actions) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final item in actions.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(child: Text(item.value)),
                const SizedBox(width: 8),
                if (session.active)
                  Chip(
                    key: ValueKey('active-${item.key}'),
                    label: Text(pcKeyName(draft[item.key] ?? 0)),
                    backgroundColor: session.pressed(item.key)
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                  )
                else
                  GestureDetector(
                    onSecondaryTapUp: editable
                        ? (d) => bindingMenu(item.key, d.globalPosition)
                        : null,
                    child: OutlinedButton(
                      key: ValueKey('map-${item.key}'),
                      onPressed: editable ? () => map(item.key) : null,
                      child: Text(
                        captureAction == item.key
                            ? '[waiting]'
                            : pcKeyName(draft[item.key] ?? 0),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Focus(
      focusNode: focus,
      onFocusChange: (has) {
        if (!has && captureAction != null)
          cancelCapture('Mapping cancelled because the app lost focus.');
        if (!has && (session.active || session.starting))
          session.stop('Gamepad paused because the app lost focus.');
      },
      onKeyEvent: (_, event) {
        final usb = event.physicalKey.usbHidUsage;
        if (captureAction != null) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.escape) {
              cancelCapture(
                'Mapping cancelled; the previous binding was kept.',
              );
            } else if (usb >> 16 == 7 &&
                PcGamepadProfile.validUsage(usb & 0xffff)) {
              final a = captureAction!;
              setState(() => draft[a] = usb & 0xffff);
              cancelCapture(
                'Binding updated. Save the profile to keep the changes.',
              );
            }
          }
          return KeyEventResult.handled;
        }
        if (!session.active || usb >> 16 != 7) return KeyEventResult.ignored;
        if (event is! KeyRepeatEvent)
          session.key(usb & 0xffff, event is KeyDownEvent);
        return KeyEventResult.handled;
      },
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Gamepad profiles',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Map your keyboard to gamepad controls. Button names and default keys follow Eden’s desktop input settings.',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'pc-profile-${store.selectedId}-$profileRevision',
                ),
                initialValue: store.selectedId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Profile'),
                items: [
                  for (final p in store.profiles)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: editable
                    ? (id) {
                        if (id != null) selectProfile(id);
                      }
                    : null,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: editable && store.profiles.length < 256
                        ? nameProfile
                        : null,
                    icon: const Icon(Icons.add),
                    label: const Text('New profile'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: editable && dirty ? saveMappings : null,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save profile'),
                  ),
                  OutlinedButton.icon(
                    onPressed: editable
                        ? () => nameProfile(rename: true)
                        : null,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Rename'),
                  ),
                  OutlinedButton.icon(
                    onPressed: editable && store.profiles.length > 1
                        ? delete
                        : null,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                  ),
                  TextButton(
                    onPressed: editable ? reset : null,
                    child: const Text('Reset mappings'),
                  ),
                ],
              ),
              if (!loading && !storageFailed)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(dirty ? 'Unsaved mappings' : 'Mappings saved'),
                ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (session.active || session.starting)
                    FilledButton.icon(
                      onPressed: () => session.stop(),
                      icon: const Icon(Icons.stop),
                      label: Text(
                        session.testing ? 'Stop test' : 'Stop gamepad',
                      ),
                    )
                  else
                    FilledButton.icon(
                      onPressed: editable && widget.connected ? start : null,
                      icon: const Icon(Icons.keyboard),
                      label: const Text('Start gamepad'),
                    ),
                  OutlinedButton.icon(
                    onPressed: editable ? testControls : null,
                    icon: const Icon(Icons.sports_esports_outlined),
                    label: const Text('Test controls'),
                  ),
                  Text(
                    session.active
                        ? '${session.testing ? 'Testing controls' : 'Keyboard input active'} · ${store.selected.name}'
                        : session.busy
                        ? 'Updating gamepad input…'
                        : 'Keyboard input stopped',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Keep this app focused while playing. Switching away pauses gamepad input.',
              ),
              if (loading || saving)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(),
                ),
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
              if (storageFailed)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: loading ? null : load,
                    child: const Text('Retry loading profiles'),
                  ),
                ),
              if (session.message.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(session.message),
                ),
              const SizedBox(height: 20),
              Text('Mappings', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(mappingHint),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (_, c) {
                  final columns = c.maxWidth >= 900
                      ? 3
                      : c.maxWidth >= 580
                      ? 2
                      : 1;
                  final w = (c.maxWidth - (columns - 1) * 12) / columns;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final g in pcMappingGroups.entries)
                        SizedBox(width: w, child: mappings(g.key, g.value)),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileNameDialog extends StatefulWidget {
  final bool rename;
  final String initial;
  final Set<String> usedNames;
  const _ProfileNameDialog({
    required this.rename,
    required this.initial,
    required this.usedNames,
  });
  @override
  State<_ProfileNameDialog> createState() => _ProfileNameDialogState();
}

class _ProfileNameDialogState extends State<_ProfileNameDialog> {
  late final text = TextEditingController(text: widget.initial);
  String? validation;
  void submit() {
    final v = text.text.trim();
    if (v.isEmpty ||
        v.length > 80 ||
        widget.usedNames.contains(v.toLowerCase())) {
      setState(
        () => validation = v.isEmpty
            ? 'Enter a profile name.'
            : v.length > 80
            ? 'Use a shorter profile name.'
            : 'That profile name is already used.',
      );
    } else {
      Navigator.pop(context, v);
    }
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.rename ? 'Rename profile' : 'New profile'),
    content: SizedBox(
      width: 360,
      child: TextField(
        controller: text,
        autofocus: true,
        maxLength: 80,
        decoration: InputDecoration(
          labelText: 'Profile name',
          errorText: validation,
        ),
        onSubmitted: (_) => submit(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: submit, child: const Text('Save')),
    ],
  );
}
