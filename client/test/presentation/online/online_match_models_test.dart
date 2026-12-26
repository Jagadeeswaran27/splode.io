import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/utils/player_config_color.dart';
import 'package:client/presentation/online/models/online_match_models.dart';

void main() {
  group('online_match_models', () {
    test('parseServerGameState parses board, lastMove, and winner', () {
      final state = parseServerGameState({
        'rows': 2,
        'cols': 2,
        'players': ['p1', 'p2'],
        'current_player_index': 1,
        'is_game_over': true,
        'winner': 'p1',
        'turn_count': 4,
        'board': [
          [
            {'owner_id': 'p1', 'orb_count': 1},
            {'orb_count': 0},
          ],
          [
            {'owner_id': '', 'orb_count': 0},
            {'owner_id': 'p1', 'orb_count': 2},
          ],
        ],
        'last_move': {
          'player_id': 'p1',
          'row': 1,
          'col': 1,
          'turn_number': 4,
          'caused_explosion': true,
        },
      });

      expect(state.rows, 2);
      expect(state.cols, 2);
      expect(state.currentPlayer, 'p2');
      expect(state.isGameOver, isTrue);
      expect(state.winner, 'p1');
      expect(state.turnCount, 4);
      expect(state.board[0][0].ownerId, 'p1');
      expect(state.board[0][0].orbCount, 1);
      expect(state.board[0][1].ownerId, isNull);
      expect(state.board[1][0].ownerId, isNull);
      expect(state.lastMove?.causedExplosion, isTrue);
      expect(state.lastMove?.turnNumber, 4);
    });

    test('OnlineMatchSnapshot parses players and builds MatchConfig', () {
      final snap = OnlineMatchSnapshot.fromJson({
        'match_id': 'm-1',
        'mode': 'ranked',
        'turn_seconds': 30,
        'turn_deadline_ms': 1700000000000,
        'players': [
          {
            'user_id': 'u-1',
            'username': 'Alice',
            'seat_index': 0,
            'color': '#F43F5E',
            'rating': 1250,
          },
          {
            'user_id': 'u-2',
            'username': '',
            'seat_index': 1,
            'color': '#06B6D4',
            'rating': 1200,
          },
        ],
        'state': {
          'rows': 6,
          'cols': 4,
          'players': ['u-1', 'u-2'],
          'current_player_index': 0,
          'is_game_over': false,
          'turn_count': 0,
          'board': List.generate(
            6,
            (_) => List.generate(4, (_) => {'orb_count': 0}),
          ),
        },
      });

      final config = snap.toMatchConfig();
      expect(config.rows, 6);
      expect(config.cols, 4);
      expect(config.isRanked, isTrue);
      expect(config.players.length, 2);
      expect(config.players[0].name, 'Alice');
      expect(config.players[0].color, const Color(0xFFF43F5E));
      expect(config.players[1].name, 'Player');
      expect(config.players[1].color, const Color(0xFF06B6D4));
    });

    test('OnlineMatchResult finds per-player result by userId', () {
      final result = OnlineMatchResult.fromJson({
        'match_id': 'm-1',
        'mode': 'ranked',
        'winner_id': 'u-1',
        'end_reason': 'resignation',
        'turn_count': 7,
        'players': [
          {
            'user_id': 'u-1',
            'result': 'win',
            'rating_before': 1200,
            'rating_after': 1216,
            'rating_delta': 16,
          },
          {
            'user_id': 'u-2',
            'result': 'loss',
            'rating_before': 1200,
            'rating_after': 1184,
            'rating_delta': -16,
          },
        ],
      });

      expect(result.endReason, 'resignation');
      expect(result.resultFor('u-1')?.ratingDelta, 16);
      expect(result.resultFor('u-2')?.result, 'loss');
      expect(result.resultFor('missing'), isNull);
    });

    test('remainingTurnMs compensates for device clock skew using serverNowMs',
        () {
      final serverNow = 1700000000000;
      final deadline = serverNow + 30000;
      final skewedLocalReceive = serverNow - 43000; // 43s behind server

      final snap = OnlineMatchSnapshot.fromJson({
        'match_id': 'm-1',
        'mode': 'ranked',
        'turn_seconds': 30,
        'turn_deadline_ms': deadline,
        'server_now_ms': serverNow,
        'players': const [],
        'state': {
          'rows': 2,
          'cols': 2,
          'players': ['u-1', 'u-2'],
          'current_player_index': 0,
          'is_game_over': false,
          'turn_count': 0,
          'board': [
            [
              {'orb_count': 0},
              {'orb_count': 0},
            ],
            [
              {'orb_count': 0},
              {'orb_count': 0},
            ],
          ],
        },
      }, receivedAtMs: skewedLocalReceive);

      // 17s later on the skewed device clock, both devices should see 13s left.
      expect(
        snap.remainingTurnMs(nowLocalMs: skewedLocalReceive + 17000),
        13000,
      );
    });
  });
}
