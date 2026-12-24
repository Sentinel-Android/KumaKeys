// SPDX-License-Identifier: GPL-3.0-or-later
// Pointer ownership/circular sticks/editable placement adapted from Eden's
// Android input overlay; Copyright 2025 Eden Emulator Project. See notices.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'control_options.dart';
import 'controller_model.dart';
import 'layout_modes.dart';
import 'eden_controls.dart';
import 'layout_editor.dart';
import 'phone_mappings.dart';
export 'eden_controls.dart';

const controllerChannel = MethodChannel(
  'dev.aditusan.devicecontroller/control',
);

class ControllerPanel extends StatefulWidget {
  final bool connected;
  final VoidCallback onEnter;
  const ControllerPanel({
    super.key,
    required this.connected,
    required this.onEnter,
  });
  @override
  State<ControllerPanel> createState() => _ControllerPanelState();
}

class _ControllerPanelState extends State<ControllerPanel> {
  ProfileStore store = ProfileStore.defaults();
  bool loading = true;
  String error = '';
  ControllerProfile get profile => store.profiles[store.selected];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final text = await controllerChannel.invokeMethod<String>('loadProfiles');
      if (mounted && text != null)
        setState(() => store = ProfileStore.decode(text));
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load profiles: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    try {
      await controllerChannel.invokeMethod('saveProfiles', {
        'json': store.encode(),
      });
    } catch (e) {
      if (mounted) setState(() => error = 'Could not save profiles: $e');
    }
  }

  Future<void> edit() async {
    widget.onEnter();
    final edited = await Navigator.of(context).push<ProfileStore>(
      MaterialPageRoute(
        builder: (_) => ProfileEditor(
          profile: profile.copy(),
          store: ProfileStore.decode(store.encode()),
        ),
      ),
    );
    if (edited != null && mounted) setState(() => store = edited);
  }

  Future<void> saveFromController(ControllerProfile changed) async {
    final candidate = ProfileStore.decode(store.encode());
    final index = candidate.profiles.indexWhere((p) => p.id == changed.id);
    if (index < 0) throw StateError('This layout was removed.');
    candidate.profiles[index] = changed.copy();
    await controllerChannel.invokeMethod('saveProfiles', {
      'json': candidate.encode(),
    });
    if (mounted) setState(() => store = candidate);
  }

  Future<void> open({bool preview = false}) async {
    widget.onEnter();
    setState(() => error = '');
    try {
      var session = 0;
      if (!preview) {
        await controllerChannel.invokeMethod('beginControls', {
          'mode': profile.mode.name,
        });
        final s = await controllerChannel.invokeMapMethod<String, dynamic>(
          'getState',
        );
        if (s?['status'] != 'connected')
          throw StateError('Connect a receiver first.');
        session = (s?['session'] as num).toInt();
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ControllerPlayScreen(
            profile: profile.copy(),
            session: session,
            preview: preview,
            onProfileChanged: saveFromController,
          ),
        ),
      );
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is PlatformException ? e.message ?? e.code : '$e',
        );
    } finally {
      if (!preview)
        await controllerChannel.invokeMethod('endControls').catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Controller', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'Controller → Profile → Layout. Profiles share mappings across their saved layouts.',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('layout-${profile.style}'),
            initialValue: profile.style,
            decoration: const InputDecoration(labelText: 'Controller'),
            items: [
              for (final m in layoutModes)
                DropdownMenuItem(value: m, child: Text(m)),
            ],
            onChanged: loading
                ? null
                : (mode) {
                    if (mode == null) return;
                    setState(() => store.selectLayout(mode));
                    save();
                  },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('profile-${store.activeProfile.id}'),
            initialValue: store.activeProfile.id,
            decoration: const InputDecoration(labelText: 'Profile'),
            items: [
              for (final group in store.groups.where(
                (g) => g.style == profile.style,
              ))
                DropdownMenuItem(value: group.id, child: Text(group.name)),
            ],
            onChanged: loading
                ? null
                : (id) {
                    if (id != null) {
                      setState(() => store.selectProfile(id));
                      save();
                    }
                  },
          ),
          const SizedBox(height: 8),
          Text(
            'Layout: ${profile.name}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Text(
            profile.mode == OutputMode.keyboard
                ? 'Touch controls press their assigned keyboard keys. Up to six ordinary keys plus modifiers can be held.'
                : 'Touch controls perform their assigned gamepad actions. Sticks are analog. The receiver sees a generic HID gamepad.',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: widget.connected && !loading ? () => open() : null,
                icon: const Icon(Icons.gamepad),
                label: const Text('Open controller'),
              ),
              OutlinedButton.icon(
                onPressed: loading ? null : () => open(preview: true),
                icon: const Icon(Icons.touch_app),
                label: const Text('Test controls'),
              ),
              OutlinedButton.icon(
                onPressed: loading ? null : edit,
                icon: const Icon(Icons.tune),
                label: const Text('Layout & mappings'),
              ),
            ],
          ),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
  );
}

class ControllerPlayScreen extends StatefulWidget {
  final ControllerProfile profile;
  final int session;
  final bool preview;
  final Future<void> Function(ControllerProfile)? onProfileChanged;
  const ControllerPlayScreen({
    super.key,
    required this.profile,
    required this.session,
    this.preview = false,
    this.onProfileChanged,
  });
  @override
  State<ControllerPlayScreen> createState() => _ControllerPlayScreenState();
}

class _ControllerPlayScreenState extends State<ControllerPlayScreen>
    with WidgetsBindingObserver {
  late final ControllerInput input;
  late ReportPump pump;
  final focus = FocusNode();
  Timer? heartbeat, monitor, rotationTimer;
  Future<void> rotationRelease = Future.value();
  bool reflowing = false, editingLayout = false, foreground = true;
  int rotationGeneration = 0;
  bool active = true, changing = false, monitoring = false;
  bool displaySettling = true;
  Timer? displayTimer;
  String error = '';
  int epoch = 0, session = 0;
  @override
  void initState() {
    super.initState();
    controllerChannel
        .invokeMethod('setControllerFullscreen', {'enabled': true})
        .catchError((_) {})
        .whenComplete(() {
          if (mounted)
            displayTimer = Timer(
              const Duration(milliseconds: 600),
              () => displaySettling = false,
            );
        });
    session = widget.session;
    input = ControllerInput(widget.profile)..addListener(changed);
    WidgetsBinding.instance.addObserver(this);
    makePump();
    heartbeat = Timer.periodic(const Duration(milliseconds: 150), (_) {
      if (active) pump.add(input.packet());
    });
    monitor = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => checkSession(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus.requestFocus();
    });
  }

  void makePump() {
    pump = ReportPump(
      (bytes) => widget.preview
          ? Future<void>.value()
          : controllerChannel.invokeMethod('inputState', {
              'session': session,
              'reportId': widget.profile.mode == OutputMode.keyboard ? 1 : 2,
              'bytes': bytes,
            }),
      (e) {
        if (mounted)
          pause('Input paused: ${e is PlatformException ? e.message : e}');
      },
    );
  }

  void changed() {
    if (active) pump.add(input.packet());
    if (mounted) setState(() {});
  }

  Future<void> checkSession() async {
    if (monitoring || !active || widget.preview) return;
    monitoring = true;
    final monitoredEpoch = epoch;
    try {
      final s = await controllerChannel.invokeMapMethod<String, dynamic>(
        'getState',
      );
      if (mounted &&
          active &&
          monitoredEpoch == epoch &&
          (s?['status'] != 'connected' || s?['session'] != session))
        pause(
          'Receiver changed or disconnected. Resume to start a fresh session.',
        );
    } catch (e) {
      if (mounted && active && monitoredEpoch == epoch)
        pause('Bluetooth unavailable: $e');
    } finally {
      monitoring = false;
    }
  }

  void pause([String detail = 'Controls paused.']) {
    active = false;
    pump.close();
    input.clear();
    epoch++;
    if (!widget.preview)
      controllerChannel.invokeMethod('endControls').catchError((_) {});
    if (mounted) setState(() => error = detail);
  }

  Future<void> resume() async {
    if (changing || !foreground) return;
    setState(() => changing = true);
    try {
      if (!widget.preview) {
        await controllerChannel.invokeMethod('beginControls', {
          'mode': widget.profile.mode.name,
        });
        final s = await controllerChannel.invokeMapMethod<String, dynamic>(
          'getState',
        );
        if (s?['status'] != 'connected')
          throw StateError('Reconnect the receiver first.');
        session = (s?['session'] as num).toInt();
      }
      if (!mounted || !foreground) {
        if (!widget.preview)
          await controllerChannel
              .invokeMethod<void>('endControls')
              .catchError((_) {});
        return;
      }
      input.clear();
      makePump();
      setState(() {
        active = true;
        error = '';
        epoch++;
      });
      focus.requestFocus();
    } catch (e) {
      if (mounted) setState(() => error = 'Unable to resume: $e');
    } finally {
      if (mounted) setState(() => changing = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (state != AppLifecycleState.resumed) {
      reflowing = false;
      rotationTimer?.cancel();
    }
    if (state != AppLifecycleState.resumed && active)
      pause('App focus changed. Resume controls when ready.');
  }

  @override
  void didChangeMetrics() {
    if (displaySettling || editingLayout || (!active && !reflowing)) return;
    final generation = ++rotationGeneration;
    if (!reflowing) {
      reflowing = true;
      active = false;
      pump.close();
      input.clear();
      epoch++;
      rotationRelease = widget.preview
          ? Future.value()
          : controllerChannel
                .invokeMethod<void>('endControls')
                .catchError((_) {});
    }
    rotationTimer?.cancel();
    rotationTimer = Timer(const Duration(milliseconds: 180), () async {
      await rotationRelease;
      if (!mounted || generation != rotationGeneration || !reflowing) return;
      await resume();
      if (mounted) setState(() => reflowing = false);
    });
    if (mounted) setState(() {});
  }

  Future<void> editOnCanvas() async {
    if (editingLayout || changing) return;
    editingLayout = true;
    reflowing = false;
    rotationTimer?.cancel();
    pause();
    if (!widget.preview)
      await controllerChannel
          .invokeMethod<void>('endControls')
          .catchError((_) {});
    if (!mounted) return;
    final changed = await Navigator.of(context).push<ControllerProfile>(
      MaterialPageRoute(
        builder: (_) => LayoutEditorScreen(
          profile: widget.profile,
          managesFullscreen: false,
          onSave: widget.onProfileChanged,
        ),
      ),
    );
    if (!mounted) return;
    if (changed != null) widget.profile.applyLayout(changed);
    editingLayout = false;
    await resume();
  }

  @override
  void dispose() {
    active = false;
    pump.close();
    displayTimer?.cancel();
    rotationTimer?.cancel();
    controllerChannel
        .invokeMethod('setControllerFullscreen', {'enabled': false})
        .catchError((_) {});
    heartbeat?.cancel();
    monitor?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    input.removeListener(changed);
    input.dispose();
    focus.dispose();
    if (!widget.preview)
      controllerChannel.invokeMethod('endControls').catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => controllerCanvasSurface(
    Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: focus,
        onFocusChange: (hasFocus) {
          if (!hasFocus && active) pause('Controls paused.');
        },
        onKeyEvent: (node, event) {
          if (!active || event is KeyRepeatEvent) return KeyEventResult.ignored;
          final usb = event.physicalKey.usbHidUsage;
          if (usb >> 16 != 7) return KeyEventResult.ignored;
          input.key(usb & 0xffff, event is KeyDownEvent);
          return KeyEventResult.handled;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (widget.profile.style == 'Strato' &&
                MediaQuery.sizeOf(context).width <
                    MediaQuery.sizeOf(context).height &&
                !widget.profile.portraitConfigured)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'No portrait layout yet',
                      style: TextStyle(color: Colors.white, fontSize: 20),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: editOnCanvas,
                      child: const Text('Create portrait layout'),
                    ),
                  ],
                ),
              )
            else
              AbsorbPointer(
                absorbing: !active,
                child: ControllerCanvas(
                  key: ValueKey(epoch),
                  profile: widget.profile,
                  input: input,
                  onMenu: () => pause(),
                ),
              ),
            if (active)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Pause controls',
                        onPressed: () => pause(),
                        icon: const Icon(
                          Icons.more_horiz,
                          color: Colors.white54,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit layout',
                        onPressed: editOnCanvas,
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (!active && !reflowing && !editingLayout)
              ColoredBox(
                color: Colors.black54,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.preview
                                  ? 'Test controls'
                                  : 'Controller paused',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            Text(error),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: changing ? null : resume,
                              child: const Text('Resume'),
                            ),
                            OutlinedButton.icon(
                              onPressed: editOnCanvas,
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Edit layout'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Close controller'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class ProfileEditor extends StatefulWidget {
  final ControllerProfile profile;
  final ProfileStore? store;
  const ProfileEditor({super.key, required this.profile, this.store});
  @override
  State<ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<ProfileEditor> {
  String error = '';
  bool saving = false;
  bool landscape = false;
  String selected = 'leftStick';
  ControllerProfile get p =>
      widget.store?.profiles[widget.store!.selected] ?? widget.profile;
  @override
  void dispose() {
    super.dispose();
  }

  Future<void> commit() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      if (widget.store != null) {
        widget.store!.rememberSelection();
        await controllerChannel.invokeMethod('saveProfiles', {
          'json': widget.store!.encode(),
        });
      }
      if (mounted) Navigator.pop(context, widget.store ?? p);
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Could not save: $e');
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error)));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void newLayout() {
    final store = widget.store;
    if (store == null) return;
    final style = p.style, mode = p.mode;
    var index = 1;
    String title;
    do {
      title = '$style layout ${index++}';
    } while (store.profiles.any(
      (q) => store.belongsToActiveProfile(q) && q.name == title,
    ));
    final fresh = ControllerProfile.preset(style)
      ..name = title
      ..mode = mode;
    setState(() {
      store.addLayout(fresh);
    });
  }

  Future<void> rename() async {
    final field = TextEditingController(text: p.name);
    final title = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Edit layout name'),
        content: TextField(
          controller: field,
          autofocus: true,
          maxLength: 48,
          decoration: const InputDecoration(labelText: 'Layout name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (field.text.trim().isNotEmpty)
                Navigator.pop(c, field.text.trim());
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    if (title != null && mounted) setState(() => p.name = title);
    // The dialog may still be animating; let Flutter release its field first.
    Future<void>.delayed(const Duration(milliseconds: 400), field.dispose);
  }

  Future<void> deleteLayout() async {
    final store = widget.store;
    if (store == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete ${p.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true && mounted)
      setState(() {
        store.deleteActiveLayout();
      });
  }

  Future<void> profileName({required bool create}) async {
    final store = widget.store;
    if (store == null) return;
    final group = store.activeProfile;
    final field = TextEditingController(text: create ? '' : group.name);
    final value = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(create ? 'New profile' : 'Edit profile name'),
        content: TextField(
          controller: field,
          autofocus: true,
          maxLength: 48,
          decoration: const InputDecoration(labelText: 'Profile name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final name = field.text.trim();
              if (name.isEmpty ||
                  store.groups.any(
                    (g) =>
                        g.style == group.style &&
                        g.name == name &&
                        (create || g.id != group.id),
                  ))
                return;
              Navigator.pop(c, name);
            },
            child: Text(create ? 'Create profile' : 'Rename'),
          ),
        ],
      ),
    );
    if (value != null && mounted)
      setState(() {
        if (create) {
          store.createProfile(value);
        } else {
          group.name = value;
        }
      });
    Future<void>.delayed(const Duration(milliseconds: 400), field.dispose);
  }

  Future<void> deleteProfile() async {
    final store = widget.store;
    if (store == null) return;
    final group = store.activeProfile;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete profile ${group.name}?'),
        content: Text(
          'This removes its ${group.layoutIds.length} saved layouts.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete profile'),
          ),
        ],
      ),
    );
    if (yes == true && mounted) setState(store.deleteActiveProfile);
  }

  Future<void> openCanvasEditor() async {
    final changed = await Navigator.of(context).push<ControllerProfile>(
      MaterialPageRoute(builder: (_) => LayoutEditorScreen(profile: p)),
    );
    if (changed != null && mounted) setState(() => p.applyLayout(changed));
  }

  Widget slider(
    String title,
    double value,
    double min,
    double max,
    ValueChanged<double> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$title: ${value.toStringAsFixed(2)}'),
      Slider(
        value: value,
        min: min,
        max: max,
        divisions: title == 'Control size' && p.style == 'Eden'
            ? 35
            : title.startsWith('Overall size') ||
                  title == 'Citra control size (%)'
            ? 150
            : title == 'Grid size (pixels)'
            ? 112
            : title.contains('opacity') || title.startsWith('Opacity')
            ? (p.style == 'Strato' ? 255 : 100)
            : null,
        onChanged: (v) => setState(() => change(v)),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (!modePositions(p.style, landscape).containsKey(selected))
      selected = modePositions(p.style, landscape).keys.first;

    return Scaffold(
      appBar: AppBar(
        title: Text('${p.style} · Layout & mappings'),
        actions: [
          TextButton(
            onPressed: saving ? null : commit,
            child: Text(saving ? 'Saving…' : 'Save'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        maintainBottomViewPadding: true,
        child: DefaultTabController(
          length: 3,
          child: Column(
            children: [
              const TabBar(
                tabs: [
                  Tab(text: 'Layout'),
                  Tab(text: 'Sticks'),
                  Tab(text: 'Mappings'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (widget.store != null) ...[
                          Text(
                            'PROFILE',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            key: ValueKey(
                              'editor-profile-${widget.store!.activeProfile.id}',
                            ),
                            initialValue: widget.store!.activeProfile.id,
                            decoration: const InputDecoration(
                              labelText: 'Profile',
                            ),
                            items: [
                              for (final group in widget.store!.groups.where(
                                (g) => g.style == p.style,
                              ))
                                DropdownMenuItem(
                                  value: group.id,
                                  child: Text(group.name),
                                ),
                            ],
                            onChanged: (id) {
                              if (id != null)
                                setState(() => widget.store!.selectProfile(id));
                            },
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              TextButton.icon(
                                onPressed:
                                    widget.store!.groups
                                            .where((g) => g.style == p.style)
                                            .length >=
                                        20
                                    ? null
                                    : () => profileName(create: true),
                                icon: const Icon(
                                  Icons.create_new_folder_outlined,
                                ),
                                label: const Text('New profile'),
                              ),
                              IconButton(
                                tooltip: 'Edit profile name',
                                onPressed: () => profileName(create: false),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete profile',
                                onPressed:
                                    widget.store!.groups
                                            .where((g) => g.style == p.style)
                                            .length <=
                                        1
                                    ? null
                                    : deleteProfile,
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                          const Text(
                            'Mappings, output and stick response are shared by all layouts in this profile.',
                          ),
                          const Divider(height: 32),
                          Text(
                            'LAYOUT',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<int>(
                            key: ValueKey('saved-${widget.store!.selected}'),
                            initialValue: widget.store!.selected,
                            decoration: const InputDecoration(
                              labelText: 'Saved layouts',
                            ),
                            items: [
                              for (
                                var i = 0;
                                i < widget.store!.profiles.length;
                                i++
                              )
                                if (widget.store!.belongsToActiveProfile(
                                  widget.store!.profiles[i],
                                ))
                                  DropdownMenuItem(
                                    value: i,
                                    child: Text(widget.store!.profiles[i].name),
                                  ),
                            ],
                            onChanged: (i) {
                              if (i != null)
                                setState(() {
                                  widget.store!.selected = i;
                                  widget.store!.rememberSelection();
                                });
                            },
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              FilledButton.icon(
                                onPressed:
                                    widget.store!.profiles
                                            .where(
                                              (q) => widget.store!
                                                  .belongsToActiveProfile(q),
                                            )
                                            .length >=
                                        20
                                    ? null
                                    : newLayout,
                                icon: const Icon(Icons.add),
                                label: const Text('New'),
                              ),
                              if (widget.store!.profiles
                                      .where(
                                        (q) => widget.store!
                                            .belongsToActiveProfile(q),
                                      )
                                      .length >
                                  1)
                                TextButton(
                                  onPressed: deleteLayout,
                                  child: const Text('Delete'),
                                ),
                            ],
                          ),
                        ],
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(p.name),
                          subtitle: const Text('Layout name'),
                          trailing: IconButton(
                            tooltip: 'Edit layout name',
                            onPressed: rename,
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: openCanvasEditor,
                          icon: const Icon(Icons.open_in_full),
                          label: const Text('Edit layout'),
                        ),
                        const SizedBox(height: 12),
                        if (error.isNotEmpty)
                          Text(
                            error,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        if (p.style == 'Citra')
                          slider(
                            'Citra control size (%)',
                            p.overlayScale + 50,
                            50,
                            200,
                            (v) => p.overlayScale = v.roundToDouble() - 50,
                          ),
                        if (p.style == 'Eden')
                          slider(
                            'Overall size (default 50%)',
                            p.overlayScale,
                            0,
                            150,
                            (v) => p.overlayScale = v.roundToDouble(),
                          ),
                        if (p.style == 'Eden')
                          slider(
                            'Overall opacity (%)',
                            p.overlayOpacity * 100,
                            0,
                            100,
                            (v) => p.overlayOpacity = v.round() / 100,
                          ),
                        if (p.style == 'Eden')
                          ControlSwitch(
                            title: const Text('Snap to grid'),
                            value: p.snapToGrid,
                            onChanged: (v) => setState(() => p.snapToGrid = v),
                          ),
                        if (p.style == 'Eden' && p.snapToGrid)
                          slider(
                            'Grid size (pixels)',
                            p.gridSize.toDouble(),
                            16,
                            128,
                            (v) => p.gridSize = v.round(),
                          ),
                        ControlSwitch(
                          title: const Text('Relative stick centre'),
                          value: p.relativeCenter,
                          onChanged: (v) =>
                              setState(() => p.relativeCenter = v),
                        ),
                        if (p.style != 'Strato')
                          ControlSwitch(
                            title: const Text('Slide on D-pad'),
                            value: p.dpadSlide,
                            onChanged: (v) => setState(() => p.dpadSlide = v),
                          ),
                        TextButton(
                          onPressed: () => setState(() {
                            p.overlayScale = 50;
                            p.overlayOpacity = 1;
                            for (final c in [
                              ...p.portrait.values,
                              ...p.landscape.values,
                            ]) {
                              c.scale = 1;
                              c.opacity = p.style == 'Strato' ? 128 / 255 : 1;
                            }
                          }),
                          child: Text(
                            p.style == 'Strato'
                                ? 'Reset sizes and opacity'
                                : 'Reset adjustments',
                          ),
                        ),
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text(
                          'Adjust touch-stick movement. Keyboard mode presses the keys assigned to each direction.',
                        ),
                        const SizedBox(height: 16),
                        for (final item in [
                          ('Left stick', p.leftStick),
                          ('Right stick', p.rightStick),
                        ]) ...[
                          Text(
                            item.$1,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          slider(
                            'Sensitivity',
                            item.$2.sensitivity,
                            .25,
                            2,
                            (v) => item.$2.sensitivity = v,
                          ),
                          slider(
                            'Dead zone',
                            item.$2.deadZone,
                            0,
                            .45,
                            (v) => item.$2.deadZone = v,
                          ),
                          slider(
                            'Response curve',
                            item.$2.curve,
                            .5,
                            2.5,
                            (v) => item.$2.curve = v,
                          ),
                          const Text(
                            'Curve 1 is linear. Higher values give finer movement near the centre.',
                          ),
                          ControlSwitch(
                            title: const Text('Invert X'),
                            value: item.$2.invertX,
                            onChanged: (v) =>
                                setState(() => item.$2.invertX = v),
                          ),
                          ControlSwitch(
                            title: const Text('Invert Y'),
                            value: item.$2.invertY,
                            onChanged: (v) =>
                                setState(() => item.$2.invertY = v),
                          ),
                          const Divider(),
                        ],
                      ],
                    ),
                    ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (widget.store != null) ...[
                          Text(
                            'Profile: ${widget.store!.activeProfile.name}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            'Applies to all ${widget.store!.activeProfile.layoutIds.length} saved layouts in this profile.',
                          ),
                          const SizedBox(height: 12),
                        ],
                        PhoneMappings(
                          profile: p,
                          onChanged: () => setState(() {}),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
