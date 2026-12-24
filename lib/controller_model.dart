// SPDX-License-Identifier: GPL-3.0-or-later
// Circular stick clamping adapted from Eden InputOverlayDrawableJoystick.kt,
// Copyright 2025 Eden Emulator Project. See THIRD_PARTY_NOTICES.md.
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'eden_layout.dart';
import 'layout_modes.dart';

enum OutputMode { keyboard, gamepad }

double number(dynamic n, double fallback, double min, double max) =>
    n is num && n.isFinite ? n.toDouble().clamp(min, max) : fallback;

class StickSettings {
  double sensitivity, deadZone, curve;
  bool invertX, invertY;
  StickSettings({
    this.sensitivity = 1,
    this.deadZone = .1,
    this.curve = 1,
    this.invertX = false,
    this.invertY = false,
  });
  (double, double) apply(double x, double y) {
    final r = math.sqrt(x * x + y * y);
    if (r <= deadZone || r == 0) return (0, 0);
    final distance = ((math.min(r, 1) - deadZone) / (1 - deadZone)).clamp(
      0.0,
      1.0,
    );
    final gain = (math.pow(distance, curve) * sensitivity).clamp(0.0, 1.0);
    return (
      x / r * gain * (invertX ? -1 : 1),
      y / r * gain * (invertY ? -1 : 1),
    );
  }

  Map<String, dynamic> toJson() => {
    'sensitivity': sensitivity,
    'deadZone': deadZone,
    'curve': curve,
    'invertX': invertX,
    'invertY': invertY,
  };
  factory StickSettings.fromJson(Map j) => StickSettings(
    sensitivity: number(j['sensitivity'], 1, .25, 2),
    deadZone: number(j['deadZone'], .1, 0, .45),
    curve: number(j['curve'], 1, .5, 2.5),
    invertX: j['invertX'] == true,
    invertY: j['invertY'] == true,
  );
}

class ControlPlacement {
  double x, y, scale, opacity;
  bool visible, toggleMode;
  int backgroundColor, textColor;
  ControlPlacement(
    this.x,
    this.y, {
    this.scale = 1,
    this.opacity = 1,
    this.visible = true,
    this.toggleMode = false,
    this.backgroundColor = 0xffffffff,
    this.textColor = 0xff000000,
  });
  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'scale': scale,
    'opacity': opacity,
    'visible': visible,
    'toggleMode': toggleMode,
    'backgroundColor': backgroundColor,
    'textColor': textColor,
  };
  factory ControlPlacement.fromJson(Map j) => ControlPlacement(
    number(j['x'], .5, 0, 1),
    number(j['y'], .5, 0, 1),
    scale: number(j['scale'], 1, .5, 4),
    opacity: number(j['opacity'], 1, 0, 1),
    visible: j['visible'] != false,
    toggleMode: j['toggleMode'] == true,
    backgroundColor: j['backgroundColor'] is int
        ? j['backgroundColor']
        : 0xffffffff,
    textColor: j['textColor'] is int ? j['textColor'] : 0xff000000,
  );
}

const buttonBits = {
  'south': 0,
  'east': 1,
  'west': 3,
  'north': 4,
  'l1': 6,
  'r1': 7,
  'l2': 8,
  'r2': 9,
  'select': 10,
  'start': 11,
  'home': 12,
  'l3': 13,
  'r3': 14,
  'capture': 15,
};
const directionActions = [
  'leftUp',
  'leftDown',
  'leftLeft',
  'leftRight',
  'rightUp',
  'rightDown',
  'rightLeft',
  'rightRight',
  'up',
  'down',
  'left',
  'right',
];
const allActions = [
  'south',
  'east',
  'west',
  'north',
  'l1',
  'r1',
  'l2',
  'r2',
  'select',
  'start',
  'home',
  'capture',
  'l3',
  'r3',
  ...directionActions,
];
const controlIds = [
  'leftStick',
  'rightStick',
  'menu',
  'up',
  'down',
  'left',
  'right',
  'dpad',
  'south',
  'east',
  'west',
  'north',
  'l1',
  'r1',
  'l2',
  'r2',
  'select',
  'start',
  'home',
  'capture',
  'l3',
  'r3',
];
Map<String, ControlPlacement> defaultLayout(
  bool landscape, [
  String mode = 'Eden',
]) => {
  for (final id in controlIds)
    id: ControlPlacement(
      modePositions(mode, landscape)[id]?.$1 ?? .5,
      modePositions(mode, landscape)[id]?.$2 ?? .5,
      opacity: mode == 'Strato' ? 128 / 255 : 1,
      visible:
          modePositions(mode, landscape).containsKey(id) &&
          !modeHidden(mode).contains(id),
    ),
};

class KeyBinding {
  int usage, modifiers;
  KeyBinding(this.usage, [this.modifiers = 0]);
  Map<String, int> toJson() => {'usage': usage, 'modifiers': modifiers};
  factory KeyBinding.fromJson(Map j) => KeyBinding(
    j['usage'] is int ? (j['usage'] as int).clamp(0, 115) : 0,
    j['modifiers'] is int ? (j['modifiers'] as int).clamp(0, 255) : 0,
  );
}

class ControllerProfile {
  static int _nextId = 0;
  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_nextId++}';
  String id = newId();
  String name, style;
  ProfileSettings? sharedSettings;
  OutputMode _mode;
  OutputMode get mode => sharedSettings?.mode ?? _mode;
  set mode(OutputMode value) {
    if (sharedSettings != null) {
      sharedSettings!.mode = value;
    } else {
      _mode = value;
    }
  }

  double overlayScale = 50, overlayOpacity = 1;
  bool snapToGrid = false;
  int gridSize = 32;
  bool relativeCenter = true, dpadSlide = true;
  bool portraitConfigured = true;
  StickSettings _leftStick, _rightStick;
  Map<String, KeyBinding> _bindings;
  Map<String, int> _pcBindings;
  Map<String, String> _gamepadBindings;
  StickSettings get leftStick => sharedSettings?.leftStick ?? _leftStick;
  set leftStick(StickSettings value) {
    if (sharedSettings != null) {
      sharedSettings!.leftStick = value;
    } else {
      _leftStick = value;
    }
  }

  StickSettings get rightStick => sharedSettings?.rightStick ?? _rightStick;
  set rightStick(StickSettings value) {
    if (sharedSettings != null) {
      sharedSettings!.rightStick = value;
    } else {
      _rightStick = value;
    }
  }

  Map<String, KeyBinding> get bindings => sharedSettings?.bindings ?? _bindings;
  set bindings(Map<String, KeyBinding> value) {
    if (sharedSettings != null) {
      sharedSettings!.bindings = value;
    } else {
      _bindings = value;
    }
  }

  Map<String, int> get pcBindings => sharedSettings?.pcBindings ?? _pcBindings;
  set pcBindings(Map<String, int> value) {
    if (sharedSettings != null) {
      sharedSettings!.pcBindings = value;
    } else {
      _pcBindings = value;
    }
  }

  Map<String, String> get gamepadBindings =>
      sharedSettings?.gamepadBindings ?? _gamepadBindings;
  set gamepadBindings(Map<String, String> value) {
    if (sharedSettings != null) {
      sharedSettings!.gamepadBindings = value;
    } else {
      _gamepadBindings = value;
    }
  }

  Map<String, ControlPlacement> portrait, landscape;
  ControllerProfile({
    required this.name,
    this.style = 'Eden',
    OutputMode mode = OutputMode.gamepad,
    StickSettings? leftStick,
    StickSettings? rightStick,
    Map<String, KeyBinding>? bindings,
    Map<String, int>? pcBindings,
    Map<String, String>? gamepadBindings,
    Map<String, ControlPlacement>? portrait,
    Map<String, ControlPlacement>? landscape,
  }) : _mode = mode,
       _leftStick = leftStick ?? StickSettings(),
       _rightStick = rightStick ?? StickSettings(),
       _bindings = bindings ?? defaultBindings(),
       _pcBindings = pcBindings ?? defaultPcBindings(),
       _gamepadBindings = gamepadBindings ?? {for (final a in allActions) a: a},
       portrait = portrait ?? defaultLayout(false, style),
       landscape = landscape ?? defaultLayout(true, style) {
    portraitConfigured = style != 'Strato';
  }
  static Map<String, KeyBinding> defaultBindings() => {
    'capture': KeyBinding(0),
    'south': KeyBinding(27),
    'east': KeyBinding(6),
    'west': KeyBinding(29),
    'north': KeyBinding(25),
    'l1': KeyBinding(20),
    'r1': KeyBinding(8),
    'l2': KeyBinding(21),
    'r2': KeyBinding(23),
    'select': KeyBinding(17),
    'start': KeyBinding(16),
    'home': KeyBinding(41),
    'l3': KeyBinding(9),
    'r3': KeyBinding(10),
    'up': KeyBinding(82),
    'down': KeyBinding(81),
    'left': KeyBinding(80),
    'right': KeyBinding(79),
    'leftUp': KeyBinding(26),
    'leftDown': KeyBinding(22),
    'leftLeft': KeyBinding(4),
    'leftRight': KeyBinding(7),
    'rightUp': KeyBinding(12),
    'rightDown': KeyBinding(14),
    'rightLeft': KeyBinding(13),
    'rightRight': KeyBinding(15),
  };
  static Map<String, int> defaultPcBindings() => {
    'capture': 0,
    'south': 13,
    'east': 14,
    'west': 24,
    'north': 12,
    'l1': 20,
    'r1': 8,
    'l2': 30,
    'r2': 32,
    'select': 43,
    'start': 44,
    'home': 41,
    'l3': 6,
    'r3': 25,
    'up': 23,
    'down': 10,
    'left': 9,
    'right': 11,
    'leftUp': 26,
    'leftDown': 22,
    'leftLeft': 4,
    'leftRight': 7,
    'rightUp': 82,
    'rightDown': 81,
    'rightLeft': 80,
    'rightRight': 79,
  };
  String label(String id) =>
      const {
        'south': 'B',
        'east': 'A',
        'west': 'Y',
        'north': 'X',
        'l1': 'L',
        'r1': 'R',
        'l2': 'ZL',
        'r2': 'ZR',
        'select': '−',
        'start': '+',
        'home': 'Home',
        'capture': 'Capture',
        'l3': 'L3',
        'r3': 'R3',
        'menu': '⌂︎',
        'up': '▲︎',
        'down': '▼︎',
        'left': '◀︎',
        'right': '▶︎',
      }[id] ??
      id;
  factory ControllerProfile.preset(String style) {
    if (!layoutModes.contains(style)) style = 'Eden';
    final p = ControllerProfile(name: style, style: style);
    p.relativeCenter = style != 'Strato';
    if (style == 'Citra')
      p.bindings.addAll({
        'east': KeyBinding(4),
        'south': KeyBinding(22),
        'north': KeyBinding(29),
        'west': KeyBinding(27),
        'l1': KeyBinding(20),
        'r1': KeyBinding(26),
        'l2': KeyBinding(30),
        'r2': KeyBinding(31),
        'home': KeyBinding(5),
        'up': KeyBinding(23),
        'down': KeyBinding(10),
        'left': KeyBinding(9),
        'right': KeyBinding(11),
        'leftUp': KeyBinding(82),
        'leftDown': KeyBinding(81),
        'leftLeft': KeyBinding(80),
        'leftRight': KeyBinding(79),
      });
    return p;
  }
  Map<String, dynamic> toJson() => {
    'name': name,
    'id': id,
    'style': style,
    'overlayScale': overlayScale,
    'overlayOpacity': overlayOpacity,
    'snapToGrid': snapToGrid,
    'gridSize': gridSize,
    'relativeCenter': relativeCenter,
    'dpadSlide': dpadSlide,
    'layoutRevision': edenLayoutRevision,
    'portraitConfigured': portraitConfigured,
    'mode': mode.name,
    'leftStick': leftStick.toJson(),
    'rightStick': rightStick.toJson(),
    'bindings': bindings.map((k, v) => MapEntry(k, v.toJson())),
    'pcBindings': pcBindings,
    'gamepadBindings': gamepadBindings,
    'portrait': portrait.map((k, v) => MapEntry(k, v.toJson())),
    'landscape': landscape.map((k, v) => MapEntry(k, v.toJson())),
  };
  factory ControllerProfile.fromJson(Map j) {
    final name = j['name'] is String ? j['name'] as String : 'Custom';
    final p = ControllerProfile(
      name: name.substring(0, math.min(48, name.length)),
      style: layoutModes.contains(j['style']) ? j['style'] : 'Eden',
      mode: j['mode'] == 'keyboard' ? OutputMode.keyboard : OutputMode.gamepad,
    );
    if (j['id'] is String &&
        (j['id'] as String).length <= 80 &&
        (j['id'] as String).isNotEmpty)
      p.id = j['id'];
    p.portraitConfigured =
        p.style != 'Strato' || j['portraitConfigured'] == true;
    p.overlayScale = number(j['overlayScale'], 50, 0, 150);
    p.overlayOpacity = number(j['overlayOpacity'], 1, 0, 1);
    p.snapToGrid = j['snapToGrid'] == true;
    p.gridSize = number(j['gridSize'], 32, 16, 128).round();
    p.relativeCenter = j['relativeCenter'] is bool
        ? j['relativeCenter']
        : p.style != 'Strato';
    p.dpadSlide = j['dpadSlide'] != false;
    if (j['leftStick'] is Map)
      p.leftStick = StickSettings.fromJson(j['leftStick']);
    if (j['rightStick'] is Map)
      p.rightStick = StickSettings.fromJson(j['rightStick']);
    for (final action in allActions) {
      final target = j['gamepadBindings'] is Map
          ? j['gamepadBindings'][action]
          : null;
      if (target == '' || allActions.contains(target))
        p.gamepadBindings[action] = target as String;
      if (j['bindings'] is Map && j['bindings'][action] is Map)
        p.bindings[action] = KeyBinding.fromJson(j['bindings'][action]);
      if (j['pcBindings'] is Map && j['pcBindings'][action] is int)
        p.pcBindings[action] = (j['pcBindings'][action] as int).clamp(0, 231);
    }
    // Upgrade 0.2.0's custom artwork/positions to the requested Eden defaults.
    // Mapping and sensitivity choices survive; new Eden edits round-trip.
    if (j['layoutRevision'] == edenLayoutRevision) {
      for (final orientation in ['portrait', 'landscape']) {
        final target = orientation == 'portrait' ? p.portrait : p.landscape;
        for (final id in controlIds) {
          if (j[orientation] is Map && j[orientation][id] is Map) {
            final placement = ControlPlacement.fromJson(j[orientation][id]);
            if (p.style == 'Strato')
              placement.scale = placement.scale.clamp(.5, 2.5);
            if (p.style != 'Strato') placement.opacity = 1;
            if (p.style == 'Citra') {
              placement.scale = 1;
              placement.opacity = 1;
            }
            target[id] = placement;
          }
        }
      }
    }
    return p;
  }
  void applyLayout(ControllerProfile source) {
    final other = source.copy();
    portrait = other.portrait;
    landscape = other.landscape;
    portraitConfigured = other.portraitConfigured;
    overlayScale = other.overlayScale;
    overlayOpacity = other.overlayOpacity;
    snapToGrid = other.snapToGrid;
    gridSize = other.gridSize;
    relativeCenter = other.relativeCenter;
    dpadSlide = other.dpadSlide;
  }

  ControllerProfile copy() => ControllerProfile.fromJson(toJson());
}

/// Input settings belong to a profile; placement and appearance belong to a layout.
class ProfileSettings {
  OutputMode mode;
  StickSettings leftStick, rightStick;
  Map<String, KeyBinding> bindings;
  Map<String, int> pcBindings;
  Map<String, String> gamepadBindings;
  ProfileSettings._(
    this.mode,
    this.leftStick,
    this.rightStick,
    this.bindings,
    this.pcBindings,
    this.gamepadBindings,
  );
  factory ProfileSettings.fromLayout(ControllerProfile p) => ProfileSettings._(
    p.mode,
    StickSettings.fromJson(p.leftStick.toJson()),
    StickSettings.fromJson(p.rightStick.toJson()),
    {
      for (final action in allActions)
        action: KeyBinding.fromJson(p.bindings[action]!.toJson()),
    },
    {for (final action in allActions) action: p.pcBindings[action]!},
    Map.of(p.gamepadBindings),
  );
  factory ProfileSettings.fromJson(Map j, String style) =>
      ProfileSettings.fromLayout(
        ControllerProfile.fromJson({...j, 'style': style}),
      );
  Map<String, dynamic> toJson() => {
    'mode': mode.name,
    'leftStick': leftStick.toJson(),
    'rightStick': rightStick.toJson(),
    'bindings': {for (final a in allActions) a: bindings[a]!.toJson()},
    'pcBindings': {for (final a in allActions) a: pcBindings[a]},
    'gamepadBindings': {for (final a in allActions) a: gamepadBindings[a]},
  };
  String get signature => jsonEncode(toJson());
}

class InputProfile {
  String id, name, style, selectedLayout;
  final List<String> layoutIds;
  final ProfileSettings settings;
  InputProfile({
    required this.name,
    required this.style,
    required this.settings,
    required this.layoutIds,
    String? id,
    String? selectedLayout,
  }) : id = id ?? ControllerProfile.newId(),
       selectedLayout = selectedLayout ?? layoutIds.first;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'style': style,
    'selectedLayout': selectedLayout,
    'layouts': layoutIds,
    'input': settings.toJson(),
  };
}

class ProfileStore {
  /// Kept as a flat index internally for compatibility with controller/editor code.
  /// Membership and all mappings are owned by [groups], never by the flat index.
  final List<ControllerProfile> profiles;
  final List<InputProfile> groups;
  int selected;
  final selectedProfiles = <String, String>{};
  ProfileStore(this.profiles, [this.selected = 0]) : groups = [] {
    _reconcile();
  }
  ProfileStore._(this.profiles, this.selected, this.groups);
  void _reconcile() {
    if (profiles.isEmpty) profiles.add(ControllerProfile.preset('Eden'));
    final unique = <String>{};
    for (final layout in profiles) {
      if (!unique.add(layout.id)) {
        layout.id = ControllerProfile.newId();
        unique.add(layout.id);
      }
    }
    final ids = profiles.map((p) => p.id).toSet();
    for (final g in groups) {
      g.layoutIds.removeWhere((id) => !ids.contains(id));
    }
    groups.removeWhere((g) => g.layoutIds.isEmpty);
    for (final layout in profiles) {
      var index = groups.indexWhere((g) => g.layoutIds.contains(layout.id));
      if (index < 0) {
        final settings = ProfileSettings.fromLayout(layout);
        index = groups.indexWhere(
          (g) =>
              g.style == layout.style &&
              g.settings.signature == settings.signature,
        );
        if (index < 0) {
          var name = groups.any((g) => g.style == layout.style)
              ? layout.name
              : 'Default';
          final base = name;
          var n = 2;
          while (groups.any((g) => g.style == layout.style && g.name == name)) {
            name = '$base ${n++}';
          }
          groups.add(
            InputProfile(
              name: name,
              style: layout.style,
              settings: settings,
              layoutIds: [layout.id],
            ),
          );
          index = groups.length - 1;
        } else {
          groups[index].layoutIds.add(layout.id);
        }
      }
      layout.sharedSettings = groups[index].settings;
    }
    for (final g in groups) {
      if (!g.layoutIds.contains(g.selectedLayout))
        g.selectedLayout = g.layoutIds.first;
    }
    selected = selected.clamp(0, profiles.length - 1);
  }

  InputProfile get activeProfile {
    _reconcile();
    return groups.firstWhere(
      (g) => g.layoutIds.contains(profiles[selected].id),
    );
  }

  bool belongsToActiveProfile(ControllerProfile p) =>
      activeProfile.layoutIds.contains(p.id);
  void rememberSelection() {
    _reconcile();
    final layout = profiles[selected];
    selectedProfiles[layout.style] = layout.id;
    activeProfile.selectedLayout = layout.id;
  }

  void selectLayout(String mode) {
    rememberSelection();
    var next = profiles.indexWhere(
      (p) => p.style == mode && p.id == selectedProfiles[mode],
    );
    if (next < 0) next = profiles.indexWhere((p) => p.style == mode);
    if (next >= 0) {
      selected = next;
      rememberSelection();
    }
  }

  void selectProfile(String id) {
    rememberSelection();
    final group = groups.firstWhere((g) => g.id == id);
    selected = profiles.indexWhere((p) => p.id == group.selectedLayout);
    rememberSelection();
  }

  void addLayout(ControllerProfile layout) {
    final group = activeProfile;
    if (layout.style != group.style)
      throw StateError('Layout belongs to another controller.');
    layout.sharedSettings = group.settings;
    profiles.add(layout);
    group.layoutIds.add(layout.id);
    selected = profiles.length - 1;
    rememberSelection();
  }

  void createProfile(String name) {
    final style = profiles[selected].style;
    final layout = ControllerProfile.preset(style)..name = 'Default layout';
    final group = InputProfile(
      name: name,
      style: style,
      settings: ProfileSettings.fromLayout(layout),
      layoutIds: [layout.id],
    );
    groups.add(group);
    layout.sharedSettings = group.settings;
    profiles.add(layout);
    selected = profiles.length - 1;
    rememberSelection();
  }

  void deleteActiveProfile() {
    final group = activeProfile;
    if (groups.where((g) => g.style == group.style).length <= 1)
      throw StateError('Keep at least one profile for this controller.');
    profiles.removeWhere((p) => group.layoutIds.contains(p.id));
    groups.remove(group);
    final next = groups.firstWhere((g) => g.style == group.style);
    selected = profiles.indexWhere((p) => p.id == next.selectedLayout);
    rememberSelection();
  }

  void deleteActiveLayout() {
    final group = activeProfile;
    if (group.layoutIds.length <= 1)
      throw StateError('Keep at least one layout for this profile.');
    final id = profiles[selected].id;
    profiles.removeAt(selected);
    group.layoutIds.remove(id);
    group.selectedLayout = group.layoutIds.first;
    selected = profiles.indexWhere((p) => p.id == group.selectedLayout);
    rememberSelection();
  }

  factory ProfileStore.defaults() =>
      ProfileStore([for (final m in layoutModes) ControllerProfile.preset(m)]);
  String encode() {
    rememberSelection();
    return jsonEncode({
      'schema': 2,
      'selected': selected,
      'selectedProfiles': selectedProfiles,
      'groups': groups.map((g) => g.toJson()).toList(),
      'profiles': profiles.map((p) {
        final j = p.toJson();
        for (final field in [
          'mode',
          'bindings',
          'pcBindings',
          'gamepadBindings',
          'leftStick',
          'rightStick',
        ]) {
          j.remove(field);
        }
        return j;
      }).toList(),
    });
  }

  factory ProfileStore.decode(String value) {
    if (value.isEmpty) return ProfileStore.defaults();
    final j = jsonDecode(value);
    if (j is! Map ||
        ![1, 2].contains(j['schema']) ||
        j['profiles'] is! List ||
        (j['profiles'] as List).isEmpty ||
        (j['profiles'] as List).length > 256)
      throw const FormatException('Unsupported profile file.');
    final raw = j['profiles'] as List;
    final oldIndex = (j['selected'] is int ? j['selected'] as int : 0).clamp(
      0,
      raw.length - 1,
    );
    final oldId = raw[oldIndex] is Map ? raw[oldIndex]['id'] : null;
    final oldName = raw[oldIndex] is Map ? raw[oldIndex]['name'] : null;
    final layouts = raw
        .where((p) => p is Map && !['Xbox', '3DS'].contains(p['style']))
        .map((p) => ControllerProfile.fromJson(p))
        .toList();
    final seen = <String>{};
    for (final p in layouts) {
      if (!seen.add(p.id)) {
        if (j['schema'] == 1) {
          p.id = ControllerProfile.newId();
          seen.add(p.id);
        } else {
          throw const FormatException('Duplicate layout identity.');
        }
      }
    }
    final groups = <InputProfile>[];
    if (j['schema'] == 2) {
      final data = j['groups'];
      if (data is! List || data.isEmpty || data.length > 64)
        throw const FormatException('Invalid profiles.');
      final memberships = <String>{}, groupIds = <String>{};
      for (final g in data) {
        if (g is! Map ||
            g['id'] is! String ||
            g['name'] is! String ||
            !layoutModes.contains(g['style']) ||
            g['layouts'] is! List ||
            g['input'] is! Map ||
            !groupIds.add(g['id']))
          throw const FormatException('Invalid profile.');
        final ids = (g['layouts'] as List).whereType<String>().toList();
        if (ids.isEmpty || ids.length > 64)
          throw const FormatException('Invalid layouts.');
        for (final id in ids) {
          if (!memberships.add(id) ||
              !layouts.any((p) => p.id == id && p.style == g['style']))
            throw const FormatException('Invalid layout membership.');
        }
        groups.add(
          InputProfile(
            id: g['id'],
            name: g['name'],
            style: g['style'],
            settings: ProfileSettings.fromJson(g['input'], g['style']),
            layoutIds: ids,
            selectedLayout: g['selectedLayout'] is String
                ? g['selectedLayout']
                : ids.first,
          ),
        );
      }
      if (memberships.length != layouts.length)
        throw const FormatException('A layout has no profile.');
    }
    for (final mode in layoutModes) {
      if (!layouts.any((p) => p.style == mode))
        layouts.add(ControllerProfile.preset(mode));
    }
    var selected = j['schema'] == 1
        ? layouts.indexWhere((p) => p.name == oldName)
        : layouts.indexWhere((p) => p.id == oldId);
    if (selected < 0) selected = layouts.indexWhere((p) => p.id == oldId);
    final result = ProfileStore._(layouts, selected < 0 ? 0 : selected, groups);
    result._reconcile();
    if (j['selectedProfiles'] is Map)
      for (final mode in layoutModes) {
        final id = j['selectedProfiles'][mode];
        if (id is String) result.selectedProfiles[mode] = id;
      }
    result.rememberSelection();
    return result;
  }
}

class ControllerInput extends ChangeNotifier {
  final ControllerProfile profile;
  final Map<String, double> _actions = {};
  final Set<int> physicalKeys = {};
  double lx = 0, ly = 0, rx = 0, ry = 0;
  ControllerInput(this.profile);
  double value(String id) => math.max(
    _actions[id] ?? 0,
    profile.mode == OutputMode.gamepad &&
            physicalKeys.contains(profile.pcBindings[id])
        ? 1
        : 0,
  );
  void action(String id, double value) {
    _actions[id] = value.clamp(0, 1);
    notifyListeners();
  }

  void stick(bool left, double x, double y) {
    if (left) {
      lx = x;
      ly = y;
    } else {
      rx = x;
      ry = y;
    }
    notifyListeners();
  }

  void dpad(int x, int y) {
    _actions['left'] = x < 0 ? 1 : 0;
    _actions['right'] = x > 0 ? 1 : 0;
    _actions['up'] = y < 0 ? 1 : 0;
    _actions['down'] = y > 0 ? 1 : 0;
    notifyListeners();
  }

  void key(int usage, bool down) {
    if (usage < 4 || (usage > 115 && usage < 224) || usage > 231) return;
    if (down) {
      physicalKeys.add(usage);
    } else {
      physicalKeys.remove(usage);
    }
    notifyListeners();
  }

  void clear() {
    _actions.clear();
    physicalKeys.clear();
    lx = ly = rx = ry = 0;
    notifyListeners();
  }

  (double, double) axis(bool left) {
    final prefix = left ? 'left' : 'right';
    final dx = value('${prefix}Right') - value('${prefix}Left'),
        dy = value('${prefix}Down') - value('${prefix}Up');
    // PC keys use full radial deflection regardless of touch-stick settings.
    if (dx != 0 || dy != 0) {
      final r = math.max(1, math.sqrt(dx * dx + dy * dy));
      return (dx / r, dy / r);
    }
    return (left ? profile.leftStick : profile.rightStick).apply(
      left ? lx : rx,
      left ? ly : ry,
    );
  }

  Uint8List packet() {
    if (profile.mode == OutputMode.keyboard) {
      final keys = <int>{...physicalKeys.where((k) => k < 224)};
      var modifiers = 0;
      for (final k in physicalKeys) {
        if (k >= 224) modifiers |= 1 << (k - 224);
      }
      void bind(String id, bool active) {
        if (!active) return;
        final b = profile.bindings[id];
        if (b == null) return;
        modifiers |= b.modifiers;
        if (b.usage != 0) keys.add(b.usage);
      }

      for (final id in allActions) {
        bind(id, (_actions[id] ?? 0) > .5);
      }
      for (final pair in [('left', axis(true)), ('right', axis(false))]) {
        bind('${pair.$1}Left', pair.$2.$1 < -.35);
        bind('${pair.$1}Right', pair.$2.$1 > .35);
        bind('${pair.$1}Up', pair.$2.$2 < -.35);
        bind('${pair.$1}Down', pair.$2.$2 > .35);
      }
      final p = Uint8List(8);
      p[0] = modifiers;
      final sorted = keys.toList()..sort();
      if (sorted.length > 6) {
        p.fillRange(2, 8, 1);
      } else {
        for (var i = 0; i < sorted.length; i++) {
          p[i + 2] = sorted[i];
        }
      }
      return p;
    }
    // Route source controls once so swaps do not cascade. Stick directions
    // retain their analog magnitude; multiple sources combine by maximum.
    final source = {for (final id in allActions) id: value(id)};
    for (final pair in [('left', axis(true)), ('right', axis(false))]) {
      source['${pair.$1}Left'] = math.max(0, -pair.$2.$1);
      source['${pair.$1}Right'] = math.max(0, pair.$2.$1);
      source['${pair.$1}Up'] = math.max(0, -pair.$2.$2);
      source['${pair.$1}Down'] = math.max(0, pair.$2.$2);
    }
    final mapped = <String, double>{};
    for (final id in allActions) {
      final target = profile.gamepadBindings[id] ?? id;
      if (allActions.contains(target))
        mapped[target] = math.max(mapped[target] ?? 0, source[id]!);
    }
    double output(String id) => mapped[id] ?? 0;
    (double, double) outputAxis(String prefix) {
      final x = output('${prefix}Right') - output('${prefix}Left');
      final y = output('${prefix}Down') - output('${prefix}Up');
      final radius = math.max(1, math.sqrt(x * x + y * y));
      return (x / radius, y / radius);
    }

    final p = Uint8List(13), data = ByteData(13);
    var buttons = 0;
    buttonBits.forEach((id, bit) {
      if (output(id) > .5) buttons |= 1 << bit;
    });
    data.setUint16(0, buttons, Endian.little);
    final x = (output('right') > .5 ? 1 : 0) - (output('left') > .5 ? 1 : 0),
        y = (output('down') > .5 ? 1 : 0) - (output('up') > .5 ? 1 : 0);
    data.setUint8(
      2,
      x == 0 && y == 0
          ? 8
          : {
              (0, -1): 0,
              (1, -1): 1,
              (1, 0): 2,
              (1, 1): 3,
              (0, 1): 4,
              (-1, 1): 5,
              (-1, 0): 6,
              (-1, -1): 7,
            }[(x, y)]!,
    );
    final l = outputAxis('left'),
        r = outputAxis('right'),
        axes = [l.$1, l.$2, r.$1, r.$2];
    // Keep signed little-endian stick axes identical on both native backends.
    assert(l.$1.isFinite && r.$1.isFinite);
    for (var i = 0; i < 4; i++) {
      data.setInt16(
        3 + i * 2,
        (axes[i].clamp(-1.0, 1.0) * 32767).round(),
        Endian.little,
      );
    }
    data.setUint8(11, (output('l2') * 255).round());
    data.setUint8(12, (output('r2') * 255).round());
    p.setAll(0, data.buffer.asUint8List());
    return p;
  }

  static Uint8List neutral(OutputMode mode) {
    final p = Uint8List(mode == OutputMode.keyboard ? 8 : 13);
    if (p.length == 13) p[2] = 8;
    return p;
  }
}

class ReportPump {
  final Future<void> Function(Uint8List) send;
  final void Function(Object) onError;
  final Queue<Uint8List> _queue = Queue();
  bool _sending = false, closed = false;
  int _generation = 0;
  ReportPump(this.send, this.onError);
  static bool sameEdges(Uint8List a, Uint8List b) =>
      a.length == b.length &&
      (a.length == 13
          ? a[0] == b[0] && a[1] == b[1] && a[2] == b[2]
          : listEquals(a, b));
  void add(Uint8List p) {
    if (closed) return;
    if (_queue.isNotEmpty && sameEdges(_queue.last, p)) _queue.removeLast();
    _queue.add(Uint8List.fromList(p));
    if (_queue.length > 32) {
      close();
      onError(StateError('Input stalled. Controls paused.'));
      return;
    }
    _drain();
  }

  Future<void> _drain() async {
    if (_sending) return;
    _sending = true;
    final token = _generation;
    try {
      while (!closed && token == _generation && _queue.isNotEmpty) {
        await send(_queue.removeFirst());
      }
    } catch (e) {
      if (!closed && token == _generation) {
        close();
        onError(e);
      }
    } finally {
      _sending = false;
    }
  }

  void close() {
    closed = true;
    _generation++;
    _queue.clear();
  }
}

String keyName(int usage) {
  if (usage == 0) return 'Unassigned';
  if (usage >= 4 && usage <= 29) return String.fromCharCode(usage + 61);
  if (usage >= 30 && usage <= 38) return '${usage - 29}';
  if (usage == 39) return '0';
  if (usage >= 58 && usage <= 69) return 'F${usage - 57}';
  return const {
        40: 'Enter',
        41: 'Esc',
        42: 'Backspace',
        43: 'Tab',
        44: 'Space',
        45: '−',
        46: '=',
        47: '[',
        48: ']',
        49: r'\',
        51: ';',
        52: "'",
        53: '`',
        54: ',',
        55: '.',
        56: '/',
        57: 'Caps Lock',
        73: 'Insert',
        74: 'Home',
        75: 'Page Up',
        76: 'Delete',
        77: 'End',
        78: 'Page Down',
        79: '→',
        80: '←',
        81: '↓',
        82: '↑',
        224: 'Left Ctrl',
        225: 'Left Shift',
        226: 'Left Alt',
        227: 'Left Win',
        228: 'Right Ctrl',
        229: 'Right Shift',
        230: 'Right Alt',
        231: 'Right Win',
      }[usage] ??
      'Key $usage';
}
