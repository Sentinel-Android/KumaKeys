// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop defaults adapted from Eden QtConfig (2026 Eden / 2023 yuzu).
// Original GPL notices and source: third_party/eden_desktop.
import 'dart:convert';

import 'controller_model.dart';

const pcActions = [...allActions, 'leftModifier', 'rightModifier'];
const edenPcKeyboardBindings = <String, int>{
  'east': 6,
  'south': 27,
  'north': 25,
  'west': 29,
  'l3': 9,
  'r3': 10,
  'l1': 20,
  'r1': 8,
  'l2': 21,
  'r2': 23,
  'start': 16,
  'select': 17,
  'left': 80,
  'up': 82,
  'right': 79,
  'down': 81,
  'home': 0,
  'capture': 0,
  'leftUp': 26,
  'leftDown': 22,
  'leftLeft': 4,
  'leftRight': 7,
  'rightUp': 12,
  'rightDown': 14,
  'rightLeft': 13,
  'rightRight': 15,
  'leftModifier': 225,
  'rightModifier': 0,
};

class PcGamepadProfile {
  final String id;
  String name;
  final Map<String, int> bindings;
  PcGamepadProfile({required this.name, String? id, Map<String, int>? bindings})
    : id = id ?? ControllerProfile.newId(),
      bindings = Map.of(bindings ?? edenPcKeyboardBindings);
  ControllerProfile inputProfile() => ControllerProfile(
    name: name,
    mode: OutputMode.gamepad,
    pcBindings: Map.of(bindings),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'bindings': {for (final a in pcActions) a: bindings[a] ?? 0},
  };
  static bool validUsage(int v) =>
      v == 0 || (v >= 4 && v <= 115) || (v >= 224 && v <= 231);
  factory PcGamepadProfile.fromJson(Map j) {
    final id = j['id'], name = j['name'], raw = j['bindings'];
    if (id is! String ||
        id.isEmpty ||
        id.length > 128 ||
        name is! String ||
        name.trim().isEmpty ||
        name.length > 80 ||
        raw is! Map)
      throw const FormatException('Invalid gamepad profile.');
    final map = <String, int>{};
    for (final a in pcActions) {
      final v = raw[a] ?? 0;
      if (v is! int || !validUsage(v))
        throw const FormatException('Invalid keyboard mapping.');
      map[a] = v;
    }
    return PcGamepadProfile(name: name.trim(), id: id, bindings: map);
  }
}

class PcGamepadStore {
  final List<PcGamepadProfile> profiles;
  String selectedId;
  PcGamepadStore(this.profiles, [String? selected])
    : selectedId = selected ?? profiles.first.id;
  PcGamepadProfile get selected =>
      profiles.firstWhere((p) => p.id == selectedId);
  factory PcGamepadStore.defaults() =>
      PcGamepadStore([PcGamepadProfile(name: 'Default')]);
  String encode() => jsonEncode({
    'schema': 1,
    'kind': 'pcGamepad',
    'selected': selectedId,
    'profiles': profiles.map((p) => p.toJson()).toList(),
  });
  factory PcGamepadStore.decode(String text) {
    final j = jsonDecode(text);
    if (j is! Map ||
        j['schema'] != 1 ||
        j['kind'] != 'pcGamepad' ||
        j['profiles'] is! List ||
        (j['profiles'] as List).isEmpty ||
        (j['profiles'] as List).length > 256)
      throw const FormatException('Unsupported PC gamepad profile file.');
    final ps = <PcGamepadProfile>[], ids = <String>{};
    for (final raw in j['profiles'] as List) {
      if (raw is! Map) throw const FormatException('Invalid gamepad profile.');
      final p = PcGamepadProfile.fromJson(raw);
      if (!ids.add(p.id)) throw const FormatException('Duplicate profile ID.');
      ps.add(p);
    }
    return PcGamepadStore(
      ps,
      ids.contains(j['selected']) ? j['selected'] as String : ps.first.id,
    );
  }
  factory PcGamepadStore.fromLegacy(String text) {
    if (text.isEmpty) return PcGamepadStore.defaults();
    final old = ProfileStore.decode(text),
        ps = <PcGamepadProfile>[],
        imported = <String, String>{};
    final active = old.activeProfile.id,
        defaults = ControllerProfile.defaultPcBindings();
    PcGamepadProfile? defaultProfile;
    for (final g in old.groups) {
      final unchanged =
          g.name == 'Default' &&
          allActions.every((a) => g.settings.pcBindings[a] == defaults[a]);
      if (unchanged && defaultProfile != null) {
        imported[g.id] = defaultProfile.id;
        continue;
      }
      var name = g.name.trim();
      if (name.isEmpty) name = 'Imported profile';
      if (name.length > 76) {
        var cut = 76;
        final c = name.codeUnitAt(cut - 1);
        if (c >= 0xd800 && c <= 0xdbff) cut--;
        name = name.substring(0, cut);
      }
      final base = name;
      var n = 2;
      while (ps.any((p) => p.name.toLowerCase() == name.toLowerCase())) {
        name = '$base ${n++}';
      }
      final p = PcGamepadProfile(
        name: name,
        bindings: unchanged
            ? edenPcKeyboardBindings
            : {...g.settings.pcBindings, 'leftModifier': 0, 'rightModifier': 0},
      );
      ps.add(p);
      imported[g.id] = p.id;
      if (unchanged) defaultProfile = p;
    }
    return PcGamepadStore(ps, imported[active]);
  }
}

const pcMappingGroups = <String, Map<String, String>>{
  'Left stick': {
    'leftUp': 'Up',
    'leftDown': 'Down',
    'leftLeft': 'Left',
    'leftRight': 'Right',
    'leftModifier': 'Modifier',
  },
  'Right stick': {
    'rightUp': 'Up',
    'rightDown': 'Down',
    'rightLeft': 'Left',
    'rightRight': 'Right',
    'rightModifier': 'Modifier',
  },
  'D-pad': {'up': 'Up', 'down': 'Down', 'left': 'Left', 'right': 'Right'},
  'Buttons': {'south': 'B', 'east': 'A', 'west': 'Y', 'north': 'X'},
  'Shoulders': {'l1': 'L', 'r1': 'R', 'l2': 'ZL', 'r2': 'ZR'},
  'Other buttons': {
    'l3': 'L3',
    'r3': 'R3',
    'select': '−',
    'start': '+',
    'home': 'Home',
    'capture': 'Capture',
  },
};
String pcKeyName(int u) =>
    const {
      70: 'Print screen',
      71: 'Scroll lock',
      72: 'Pause',
      79: 'Right arrow',
      80: 'Left arrow',
      81: 'Down arrow',
      82: 'Up arrow',
      83: 'Num lock',
      84: 'Numpad /',
      85: 'Numpad *',
      86: 'Numpad −',
      87: 'Numpad +',
      88: 'Numpad Enter',
      89: 'Numpad 1',
      90: 'Numpad 2',
      91: 'Numpad 3',
      92: 'Numpad 4',
      93: 'Numpad 5',
      94: 'Numpad 6',
      95: 'Numpad 7',
      96: 'Numpad 8',
      97: 'Numpad 9',
      98: 'Numpad 0',
      99: 'Numpad .',
      101: 'Menu',
      103: 'Numpad =',
    }[u] ??
    keyName(u);

class PcKeyboardGamepadInput extends ControllerInput {
  final Map<String, int> modifiers;
  PcKeyboardGamepadInput(PcGamepadProfile p)
    : modifiers = {
        'leftModifier': p.bindings['leftModifier'] ?? 0,
        'rightModifier': p.bindings['rightModifier'] ?? 0,
      },
      super(p.inputProfile());
  @override
  (double, double) axis(bool left) {
    final p = super.axis(left),
        m = modifiers[left ? 'leftModifier' : 'rightModifier'] ?? 0;
    return m != 0 && physicalKeys.contains(m) ? (p.$1 * .5, p.$2 * .5) : p;
  }
}
