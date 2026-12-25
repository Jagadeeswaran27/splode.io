import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/match_config.dart';

/// A participant row from `public.match_players` enriched with profile data.
class OnlineHistoryPlayer {
  final String userId;
  final String username;
  final String? avatarUrl;
  final int seatIndex;
  final Color color;
  final int ratingBefore;
  final int? ratingAfter;
  final int ratingDelta;
  final String result;

  const OnlineHistoryPlayer({
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.seatIndex,
    required this.color,
    required this.ratingBefore,
    this.ratingAfter,
    required this.ratingDelta,
    required this.result,
  });

  factory OnlineHistoryPlayer.fromJson(
    Map<String, dynamic> json, {
    String? username,
    String? avatarUrl,
  }) {
    final cleanName = username?.trim();
    return OnlineHistoryPlayer(
      userId: json['user_id'] as String,
      username: (cleanName == null || cleanName.isEmpty)
          ? 'Opponent'
          : cleanName,
      avatarUrl: avatarUrl,
      seatIndex: json['seat_index'] as int? ?? 0,
      color: _parseHexColor(json['color'] as String?),
      ratingBefore: json['rating_before'] as int? ?? 1200,
      ratingAfter: json['rating_after'] as int?,
      ratingDelta: json['rating_delta'] as int? ?? 0,
      result: (json['result'] as String?) ?? 'draw',
    );
  }
}

/// Completed online multiplayer match summary from `public.matches`.
class OnlineHistoryMatch {
  final String id;
  final String mode;
  final int rows;
  final int cols;
  final int turnSeconds;
  final String status;
  final String? winnerId;
  final String? endReason;
  final int turnCount;
  final DateTime startedAt;
  final DateTime? endedAt;
  final List<OnlineHistoryPlayer> players;

  const OnlineHistoryMatch({
    required this.id,
    required this.mode,
    required this.rows,
    required this.cols,
    required this.turnSeconds,
    required this.status,
    this.winnerId,
    this.endReason,
    required this.turnCount,
    required this.startedAt,
    this.endedAt,
    required this.players,
  });

  factory OnlineHistoryMatch.fromJson(
    Map<String, dynamic> json, {
    required Map<String, ({String username, String? avatarUrl})> profilesById,
    String? currentUserId,
  }) {
    final rawPlayers = (json['match_players'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    final parsedPlayers =
        rawPlayers.map((row) {
          final userId = row['user_id'] as String;
          final profile = profilesById[userId];
          final fallbackName = userId == currentUserId ? 'You' : 'Opponent';
          return OnlineHistoryPlayer.fromJson(
            row,
            username: profile?.username ?? fallbackName,
            avatarUrl: profile?.avatarUrl,
          );
        }).toList()..sort((a, b) => a.seatIndex.compareTo(b.seatIndex));

    return OnlineHistoryMatch(
      id: json['id'] as String,
      mode: (json['mode'] as String?) ?? 'ranked',
      rows: json['rows'] as int? ?? 9,
      cols: json['cols'] as int? ?? 6,
      turnSeconds: json['turn_seconds'] as int? ?? 30,
      status: (json['status'] as String?) ?? 'finished',
      winnerId: json['winner_id'] as String?,
      endReason: json['end_reason'] as String?,
      turnCount: json['turn_count'] as int? ?? 0,
      startedAt: DateTime.parse(json['started_at'] as String),
      endedAt: json['ended_at'] != null
          ? DateTime.parse(json['ended_at'] as String)
          : null,
      players: parsedPlayers,
    );
  }

  bool get isRanked => mode == 'ranked';

  String get boardLabel => '$rows×$cols';

  DateTime get completedAt => endedAt ?? startedAt;

  String get endReasonLabel {
    switch (endReason) {
      case 'elimination':
        return 'Elimination';
      case 'resign':
        return 'Resignation';
      case 'timeout':
        return 'Timeout';
      case 'abandon':
        return 'Abandoned';
      case 'draw':
        return 'Draw';
      default:
        return 'Completed';
    }
  }

  OnlineHistoryPlayer? playerFor(String? userId) {
    if (userId == null) return null;
    for (final p in players) {
      if (p.userId == userId) return p;
    }
    return null;
  }

  OnlineHistoryPlayer? opponentOf(String? userId) {
    if (userId == null) {
      return players.length > 1 ? players[1] : null;
    }
    for (final p in players) {
      if (p.userId != userId) return p;
    }
    return null;
  }

  String resultFor(String? userId) {
    final mine = playerFor(userId);
    if (mine != null) return mine.result;
    if (winnerId == null) return 'draw';
    return winnerId == userId ? 'win' : 'loss';
  }

  /// Builds a [MatchConfig] so [GameBoardWidget] and [MatchReplaySheet] can
  /// render this archived match identically to a live online game.
  MatchConfig toMatchConfig() {
    return MatchConfig(
      rows: rows,
      cols: cols,
      isRanked: isRanked,
      players: players
          .map(
            (p) => PlayerConfig(
              id: p.userId,
              name: p.username,
              color: p.color,
            ),
          )
          .toList(),
    );
  }
}

/// A single persisted move from `public.match_moves`.
class OnlineHistoryMove {
  final int turnNumber;
  final String userId;
  final int row;
  final int col;
  final bool causedExplosion;
  final DateTime playedAt;

  const OnlineHistoryMove({
    required this.turnNumber,
    required this.userId,
    required this.row,
    required this.col,
    required this.causedExplosion,
    required this.playedAt,
  });

  factory OnlineHistoryMove.fromJson(Map<String, dynamic> json) {
    return OnlineHistoryMove(
      turnNumber: json['turn_number'] as int,
      userId: json['user_id'] as String,
      row: json['row'] as int,
      col: json['col'] as int,
      causedExplosion: json['caused_explosion'] as bool? ?? false,
      playedAt: json['played_at'] != null
          ? DateTime.parse(json['played_at'] as String)
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

Color _parseHexColor(String? hex) {
  if (hex == null || hex.isEmpty) return const Color(0xFFD4A44C);
  final clean = hex.replaceFirst('#', '');
  final value = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
  if (value == null) return const Color(0xFFD4A44C);
  return Color(value);
}
