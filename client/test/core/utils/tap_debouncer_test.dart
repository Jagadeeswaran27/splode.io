import 'package:flutter_test/flutter_test.dart';

import 'package:client/core/utils/tap_debouncer.dart';

void main() {
  group('TapDebouncer', () {
    test('blocks rapid duplicate calls within cooldown window', () {
      final debouncer = TapDebouncer(
        cooldown: const Duration(milliseconds: 500),
      );

      expect(debouncer.allow(), isTrue);
      expect(debouncer.allow(), isFalse);
      expect(debouncer.allow(), isFalse);
    });

    test('allows a call again after cooldown expires', () async {
      final debouncer = TapDebouncer(
        cooldown: const Duration(milliseconds: 40),
      );

      expect(debouncer.allow(), isTrue);
      expect(debouncer.allow(), isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 55));
      expect(debouncer.allow(), isTrue);
    });
  });
}
