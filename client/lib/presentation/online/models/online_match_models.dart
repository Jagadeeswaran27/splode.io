import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';
import 'package:client/domain/models/move_record.dart';
import 'package:client/presentation/core/utils/color_utils.dart';

/// A seated player returned inside server match snapshots.
class OnlinePlayer {
  final String userId;
  final String username;
  final int seatIndex;
  final Color color;
  final int rating;

  const OnlinePlayer({
    required this.userId,
    required this.username,
    required this.seatIndex,
    required this.color,
    required this.rating,
  });

  factory OnlinePlayer.fromJson(Map<String, dynamic> json) {
    final name = (json['username'] as String?)?.trim();
    return OnlinePlayer(
      userId: json['user_id'] as String,
      username: (name == null || name.isEmpty) ? 'Player' : name,
      seatIndex: json['seat_index'] as int? ?? 0,
      color: parseHexColor(json['color'] as String?),
      rating: json['rating'] as int? ?? 1200,
    );
  }
}

/// Authoritative match snapshot pushed by the Go WebSocket server.
class OnlineMatchSnapshot {
  final String matchId;
  final String mode;
  final String? roomCode;
  final String? hostId;
  final int turnSeconds;
  final int turnDeadlineMs;
  final int serverNowMs;
  final int receivedAtMs;
  final Map<String, int> disconnectedDeadlinesMs;
  final List<OnlinePlayer> players;
  final GameState state;
  final String? endReason;

  const OnlineMatchSnapshot({
    required this.matchId,
    required this.mode,
    this.roomCode,
    this.hostId,
    required this.turnSeconds,
    required this.turnDeadlineMs,
    this.serverNowMs = 0,
    this.receivedAtMs = 0,
    this.disconnectedDeadlinesMs = const {},
    required this.players,
    required this.state,
    this.endReason,
  });

  bool get isCustomRoom => roomCode != null && roomCode!.isNotEmpty;

  factory OnlineMatchSnapshot.fromJson(
    Map<String, dynamic> json, {
    int? receivedAtMs,
  }) {
    final rawDeadlines =
        json['disconnected_deadlines_ms'] as Map<String, dynamic>?;
    final deadlines = <String, int>{};
    if (rawDeadlines != null) {
      for (final entry in rawDeadlines.entries) {
        if (entry.value is num) {
          deadlines[entry.key] = (entry.value as num).toInt();
        }
      }
    }
    return OnlineMatchSnapshot(
      matchId: json['match_id'] as String,
      mode: json['mode'] as String? ?? 'ranked',
      roomCode: json['room_code'] as String?,
      hostId: json['host_id'] as String?,
      turnSeconds: json['turn_seconds'] as int? ?? 30,
      turnDeadlineMs: json['turn_deadline_ms'] as int? ?? 0,
      serverNowMs: json['server_now_ms'] as int? ?? 0,
      receivedAtMs: receivedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      disconnectedDeadlinesMs: deadlines,
      players: (json['players'] as List<dynamic>? ?? const [])
          .map((p) => OnlinePlayer.fromJson(p as Map<String, dynamic>))
          .toList(),
      state: parseServerGameState(json['state'] as Map<String, dynamic>),
      endReason: json['end_reason'] as String?,
    );
  }

  /// Remaining turn time in milliseconds adjusted for device-vs-server clock skew.
  int remainingTurnMs({int? nowLocalMs}) {
    final localNow = nowLocalMs ?? DateTime.now().millisecondsSinceEpoch;
    final serverOffsetMs =
        serverNowMs > 0 && receivedAtMs > 0 ? serverNowMs - receivedAtMs : 0;
    return turnDeadlineMs - (localNow + serverOffsetMs);
  }

  /// Builds a [MatchConfig] so the existing [GameBoardWidget] can render online matches.
  MatchConfig toMatchConfig() {
    return MatchConfig(
      rows: state.rows,
      cols: state.cols,
      isRanked: mode == 'ranked',
      players: players
          .map(
            (p) => PlayerConfig(
              id: p.userId,
              name: p.username,
              colorValue: p.color.toARGB32(),
            ),
          )
          .toList(),
    );
  }
}

/// Per-player summary in a finished match result.
class OnlinePlayerResult {
  final String userId;
  final String result;
  final int ratingBefore;
  final int ratingAfter;
  final int ratingDelta;

  const OnlinePlayerResult({
    required this.userId,
    required this.result,
    required this.ratingBefore,
    required this.ratingAfter,
    required this.ratingDelta,
  });

  factory OnlinePlayerResult.fromJson(Map<String, dynamic> json) {
    return OnlinePlayerResult(
      userId: json['user_id'] as String,
      result: json['result'] as String? ?? 'draw',
      ratingBefore: json['rating_before'] as int? ?? 1200,
      ratingAfter: json['rating_after'] as int? ?? 1200,
      ratingDelta: json['rating_delta'] as int? ?? 0,
    );
  }
}

/// Final outcome emitted on `match.over`.
class OnlineMatchResult {
  final String matchId;
  final String mode;
  final String? winnerId;
  final String endReason;
  final int turnCount;
  final List<OnlinePlayerResult> players;

  const OnlineMatchResult({
    required this.matchId,
    required this.mode,
    this.winnerId,
    required this.endReason,
    required this.turnCount,
    required this.players,
  });

  factory OnlineMatchResult.fromJson(Map<String, dynamic> json) {
    return OnlineMatchResult(
      matchId: json['match_id'] as String,
      mode: json['mode'] as String? ?? 'ranked',
      winnerId: json['winner_id'] as String?,
      endReason: json['end_reason'] as String? ?? 'elimination',
      turnCount: json['turn_count'] as int? ?? 0,
      players: (json['players'] as List<dynamic>? ?? const [])
          .map((p) => OnlinePlayerResult.fromJson(p as Map<String, dynamic>))
          .toList(),
    );
  }

  OnlinePlayerResult? resultFor(String userId) {
    for (final p in players) {
      if (p.userId == userId) return p;
    }
    return null;
  }
}

/// Parses the snake_case Go `game.State` JSON into the Flutter domain [GameState].
GameState parseServerGameState(Map<String, dynamic> json) {
  final rawBoard = json['board'] as List<dynamic>? ?? const [];
  final board = rawBoard
      .map(
        (row) => (row as List<dynamic>)
            .map((cell) {
              final map = cell as Map<String, dynamic>;
              final owner = map['owner_id'] as String?;
              return Cell(
                ownerId: (owner == null || owner.isEmpty) ? null : owner,
                orbCount: map['orb_count'] as int? ?? 0,
              );
            })
            .toList(),
      )
      .toList();

  final rawLastMove = json['last_move'] as Map<String, dynamic>?;
  final lastMove = rawLastMove != null
      ? MoveRecord(
          playerId: rawLastMove['player_id'] as String,
          row: rawLastMove['row'] as int,
          col: rawLastMove['col'] as int,
          turnNumber: rawLastMove['turn_number'] as int,
          causedExplosion: rawLastMove['caused_explosion'] as bool? ?? false,
        )
      : null;

  final winner = json['winner'] as String?;
  return GameState(
    board: board,
    rows: json['rows'] as int,
    cols: json['cols'] as int,
    players: (json['players'] as List<dynamic>).cast<String>(),
    currentPlayerIndex: json['current_player_index'] as int? ?? 0,
    eliminatedPlayers:
        (json['eliminated_players'] as List<dynamic>?)?.cast<String>() ??
        const [],
    isGameOver: json['is_game_over'] as bool? ?? false,
    winner: (winner == null || winner.isEmpty) ? null : winner,
    turnCount: json['turn_count'] as int? ?? 0,
    lastMove: lastMove,
  );
}

