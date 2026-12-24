import 'package:flutter_test/flutter_test.dart';
import 'package:device_controller/main.dart';

void main() {
  test('typing pad handles append, backspace, and committed replacement', () {
    expect(typingDelta('hel', 'hello'), (deletes: 0, text: 'lo'));
    expect(typingDelta('hello', 'hell'), (deletes: 1, text: ''));
    expect(typingDelta('teh', 'the'), (deletes: 2, text: 'he'));
    expect(typingDelta('a', ''), (deletes: 1, text: ''));
  });
  test(
    'rejects smart quotes, emoji, and other unmapped characters before sending',
    () {
      expect(supportedText('Aa0 !@#\$%^&*()\n\t'), isTrue);
      expect(supportedText('“a”'), isFalse);
      expect(supportedText('日本語'), isFalse);
      expect(supportedText('😀'), isFalse);
    },
  );
}
