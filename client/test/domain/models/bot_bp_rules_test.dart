import 'package:flutter_test/flutter_test.dart';

import 'package:client/domain/models/bot_bp_rules.dart';

void main() {
  group('calculateBotBpDelta', () {
    test('returns 0 for casual matches regardless of difficulty', () {
      for (final difficulty in ['easy', 'medium', 'hard', 'expert']) {
        expect(
          calculateBotBpDelta(
            difficulty: difficulty,
            result: 'win',
            isRanked: false,
          ),
          0,
        );
        expect(
          calculateBotBpDelta(
            difficulty: difficulty,
            result: 'loss',
            isRanked: false,
          ),
          0,
        );
      }
    });

    test('returns 0 for easy and medium ranked matches', () {
      expect(
        calculateBotBpDelta(difficulty: 'easy', result: 'win', isRanked: true),
        0,
      );
      expect(
        calculateBotBpDelta(
          difficulty: 'medium',
          result: 'loss',
          isRanked: true,
        ),
        0,
      );
    });

    test('computes ranked deltas for hard and expert bots', () {
      expect(
        calculateBotBpDelta(difficulty: 'hard', result: 'win', isRanked: true),
        10,
      );
      expect(
        calculateBotBpDelta(difficulty: 'hard', result: 'loss', isRanked: true),
        -5,
      );
      expect(
        calculateBotBpDelta(
          difficulty: 'expert',
          result: 'win',
          isRanked: true,
        ),
        20,
      );
      expect(
        calculateBotBpDelta(
          difficulty: 'expert',
          result: 'loss',
          isRanked: true,
        ),
        -5,
      );
    });
  });
}
