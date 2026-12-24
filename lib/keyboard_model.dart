import 'package:flutter/foundation.dart';

({int deletes, String text}) typingDelta(String before, String after) {
  var prefix = 0;
  while (prefix < before.length &&
      prefix < after.length &&
      before.codeUnitAt(prefix) == after.codeUnitAt(prefix)) {
    prefix++;
  }
  return (deletes: before.length - prefix, text: after.substring(prefix));
}

bool supportedText(String text) => text.codeUnits.every(
  (c) => c == 9 || c == 10 || c == 13 || (c >= 32 && c <= 126),
);

// UI ownership bits; native bridges encode these as 16-bit Consumer usages.
const consumerUsages = [
  0xe2, // Mute
  0xea, // Volume decrement
  0xe9, // Volume increment
  0xb6, // Previous track
  0xcd, // Play / pause
  0xb5, // Next track
  0x224, // AC Back
  0x221, // AC Search
  0x223, // AC Home
  0x192, // AL Calculator
  0x19e, // AL Terminal Lock
  0x1a2, // AL Select Task/Application (Android Recent apps)
  0x18a, // AL Mail
  0x70, // Display brightness decrement
  0x6f, // Display brightness increment
];

class KeyboardStroke {
  final int usage, modifiers, consumer;
  const KeyboardStroke({this.usage = 0, this.modifiers = 0, this.consumer = 0});
}

class KeyboardHeld extends ChangeNotifier {
  final Map<Object, KeyboardStroke> _owners = {};
  void press(Object owner, KeyboardStroke key) {
    _owners[owner] = key;
    notifyListeners();
  }

  void release(Object owner) {
    if (_owners.remove(owner) != null) notifyListeners();
  }

  void clear() {
    if (_owners.isNotEmpty) {
      _owners.clear();
      notifyListeners();
    }
  }

  int get modifiers => _owners.values.fold(0, (n, k) => n | k.modifiers);
  int get consumer => _owners.values.fold(0, (n, k) => n | k.consumer);
  bool get any => _owners.isNotEmpty;
  int get count => _owners.length;
  Uint8List get packet {
    final p = Uint8List(8)..[0] = modifiers;
    final keys =
        _owners.values.map((k) => k.usage).where((k) => k != 0).toSet().toList()
          ..sort();
    if (keys.length > 6) {
      p.fillRange(2, 8, 1);
    } else {
      p.setRange(2, 2 + keys.length, keys);
    }
    return p;
  }
}
