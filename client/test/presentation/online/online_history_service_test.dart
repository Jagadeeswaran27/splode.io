import 'package:flutter_test/flutter_test.dart';

import 'package:client/domain/models/online_history_models.dart';
import 'package:client/data/services/online_history_service.dart';

OnlineHistoryMatch _sampleMatch({
  String mode = 'ranked',
  int rows = 6,
  int cols = 4,
  String? endReason = 'elimination',
}) {
  return OnlineHistoryMatch(
    id: 'm1',
    mode: mode,
    rows: rows,
    cols: cols,
    turnSeconds: 30,
    status: 'finished',
    winnerId: 'u1',
    endReason: endReason,
    turnCount: 3,
    startedAt: DateTime.utc(2026, 12, 25, 10, 0),
    endedAt: DateTime.utc(2026, 12, 25, 10, 5),
    players: const [
      OnlineHistoryPlayer(
        userId: 'u2',
        username: 'Rival',
        seatIndex: 1,
        colorValue: 0xFFF5F0E8,
        ratingBefore: 1200,
        ratingAfter: 1185,
        ratingDelta: -15,
        result: 'loss',
      ),
      OnlineHistoryPlayer(
        userId: 'u1',
        username: 'Hero',
        seatIndex: 0,
        colorValue: 0xFFD4A44C,
        ratingBefore: 1200,
        ratingAfter: 1215,
        ratingDelta: 15,
        result: 'win',
      ),
    ],
  );
}

void main() {
  group('OnlineHistoryMatch.fromJson', () {
    test('sorts players by seat_index and falls back for missing profile', () {
      final match = OnlineHistoryMatch.fromJson(
        {
          'id': 'match-42',
          'mode': 'ranked',
          'rows': 9,
          'cols': 6,
          'turn_seconds': 30,
          'status': 'finished',
          'winner_id': 'u1',
          'end_reason': 'timeout',
          'turn_count': 12,
          'started_at': '2026-12-25T10:00:00.000Z',
          'ended_at': '2026-12-25T10:04:00.000Z',
          'match_players': [
            {
              'user_id': 'u2',
              'seat_index': 1,
              'color': '#F5F0E8',
              'rating_before': 1200,
              'rating_after': 1188,
              'rating_delta': -12,
              'result': 'loss',
            },
            {
              'user_id': 'u1',
              'seat_index': 0,
              'color': '#D4A44C',
              'rating_before': 1200,
              'rating_after': 1212,
              'rating_delta': 12,
              'result': 'win',
            },
          ],
        },
        profilesById: const {
          'u1': (username: 'Alpha', avatarUrl: null),
        },
        currentUserId: 'u1',
      );

      expect(match.players.map((p) => p.userId).toList(), ['u1', 'u2']);
      expect(match.players[0].username, 'Alpha');
      expect(match.players[1].username, 'Opponent');
      expect(match.endReasonLabel, 'Timeout');
      expect(match.resultFor('u1'), 'win');
      expect(match.opponentOf('u1')?.userId, 'u2');
      expect(match.isRanked, isTrue);
      expect(match.boardLabel, '9×6');
    });
  });

  group('OnlineHistoryService.reconstructHistory', () {
    test('returns initial empty board when moves are empty', () {
      final history = OnlineHistoryService.reconstructHistory(
        _sampleMatch(),
        const [],
      );

      expect(history, hasLength(1));
      expect(history.first.turnCount, 0);
      expect(history.first.lastMove, isNull);
    });

    test('replays moves sequentially and records explosions accurately', () {
      final moves = [
        OnlineHistoryMove(
          turnNumber: 1,
          userId: 'u1',
          row: 0,
          col: 0,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 25, 10, 0, 10),
        ),
        OnlineHistoryMove(
          turnNumber: 2,
          userId: 'u2',
          row: 5,
          col: 3,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 25, 10, 0, 20),
        ),
        // Corner (0,0) has critical mass 2, so this explodes!
        OnlineHistoryMove(
          turnNumber: 3,
          userId: 'u1',
          row: 0,
          col: 0,
          causedExplosion: true,
          playedAt: DateTime.utc(2026, 12, 25, 10, 0, 30),
        ),
      ];

      final history = OnlineHistoryService.reconstructHistory(
        _sampleMatch(),
        moves,
      );

      expect(history, hasLength(4));
      expect(history[1].board[0][0].orbCount, 1);
      expect(history[1].board[0][0].ownerId, 'u1');
      expect(history[2].board[5][3].orbCount, 1);
      expect(history[2].board[5][3].ownerId, 'u2');

      // After corner explosion, (0,0) empties into (0,1) and (1,0).
      expect(history[3].lastMove?.causedExplosion, isTrue);
      expect(history[3].board[0][0].orbCount, 0);
      expect(history[3].board[0][1].ownerId, 'u1');
      expect(history[3].board[1][0].ownerId, 'u1');
      expect(history[3].board[0][1].orbCount, 1);
      expect(history[3].board[1][0].orbCount, 1);
    });

    test('stops gracefully on an invalid out-of-turn move', () {
      final moves = [
        OnlineHistoryMove(
          turnNumber: 1,
          userId: 'u2', // seat 1 cannot move first
          row: 0,
          col: 0,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 25, 10, 0, 10),
        ),
      ];

      final history = OnlineHistoryService.reconstructHistory(
        _sampleMatch(),
        moves,
      );

      expect(history, hasLength(1));
    });

    test('replays 3-player room across mid-match timeout elimination', () {
      final roomMatch = OnlineHistoryMatch(
        id: 'room-99',
        mode: 'casual',
        roomCode: '48291',
        rows: 9,
        cols: 6,
        turnSeconds: 30,
        status: 'finished',
        winnerId: 'u3',
        endReason: 'timeout',
        turnCount: 3,
        startedAt: DateTime.utc(2026, 12, 27, 10, 0),
        endedAt: DateTime.utc(2026, 12, 27, 10, 2),
        players: [
          OnlineHistoryPlayer(
            userId: 'u1',
            username: 'Alpha',
            seatIndex: 0,
            colorValue: 0xFFD4A44C,
            ratingBefore: 1200,
            ratingAfter: 1200,
            ratingDelta: 0,
            result: 'loss',
          ),
          OnlineHistoryPlayer(
            userId: 'u2',
            username: 'Beta',
            seatIndex: 1,
            colorValue: 0xFFF5F0E8,
            ratingBefore: 1200,
            ratingAfter: 1200,
            ratingDelta: 0,
            result: 'loss',
          ),
          OnlineHistoryPlayer(
            userId: 'u3',
            username: 'Gamma',
            seatIndex: 2,
            colorValue: 0xFF14B8A6,
            ratingBefore: 1200,
            ratingAfter: 1200,
            ratingDelta: 0,
            result: 'win',
          ),
        ],
        eliminations: [
          OnlineHistoryElimination(
            userId: 'u2',
            afterTurn: 2,
            reason: 'timeout',
          ),
          OnlineHistoryElimination(
            userId: 'u1',
            afterTurn: 3,
            reason: 'resign',
          ),
        ],
      );

      expect(roomMatch.isCustomRoom, isTrue);
      expect(roomMatch.isMultiplayerRoom, isTrue);
      expect(roomMatch.opponentsOf('u1').map((p) => p.userId).toList(), [
        'u2',
        'u3',
      ]);

      final moves = [
        OnlineHistoryMove(
          turnNumber: 1,
          userId: 'u1',
          row: 0,
          col: 0,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 27, 10, 0, 5),
        ),
        OnlineHistoryMove(
          turnNumber: 2,
          userId: 'u2',
          row: 4,
          col: 2,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 27, 10, 0, 10),
        ),
        // u2 times out right after turn 2 -> u3 moves next on turn 3.
        OnlineHistoryMove(
          turnNumber: 3,
          userId: 'u3',
          row: 8,
          col: 5,
          causedExplosion: false,
          playedAt: DateTime.utc(2026, 12, 27, 10, 0, 45),
        ),
      ];

      final history = OnlineHistoryService.reconstructHistory(roomMatch, moves);

      // Start + move 1 + move 2 + u2 elim + move 3 + u1 elim = 6 frames.
      expect(history, hasLength(6));
      expect(history[3].isEliminated('u2'), isTrue);
      expect(history[3].board[4][2].ownerId, isNull);
      expect(history[3].lastMove, isNull);
      expect(history[4].board[8][5].ownerId, 'u3');
      expect(history.last.isGameOver, isTrue);
      expect(history.last.winner, 'u3');
    });

    test('decodes compact match_replays tuples and recomputes explosions', () {
      final match = _sampleMatch();
      final decoded = OnlineHistoryService.decodeReplayTuples(
        const [
          [0, 0, 0],
          [1, 5, 3],
          [0, 0, 0],
        ],
        match.players,
      );

      expect(decoded, hasLength(3));
      expect(decoded[0].userId, 'u1');
      expect(decoded[0].turnNumber, 1);
      expect(decoded[1].userId, 'u2');
      expect(decoded[1].turnNumber, 2);
      expect(decoded[2].userId, 'u1');
      expect(decoded[2].turnNumber, 3);

      final history = OnlineHistoryService.reconstructHistory(match, decoded);
      expect(history, hasLength(4));
      expect(history[3].lastMove?.causedExplosion, isTrue);
      expect(history[3].board[0][0].orbCount, 0);
      expect(history[3].board[0][1].ownerId, 'u1');
      expect(history[3].board[1][0].ownerId, 'u1');
    });
  });
}
