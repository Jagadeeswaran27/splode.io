import 'package:client/domain/models/match_config.dart';

int _parseHexColorValue(String? hex, {int fallback = 0xFFD4A44C}) {
  if (hex == null || hex.isEmpty) return fallback;
  final clean = hex.replaceFirst('#', '');
  final value = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
  return value ?? fallback;
}

/// A participant row from `public.match_players` enriched with profile data.
class OnlineHistoryPlayer {
  final String userId;
  final String username;
  final String? avatarUrl;
  final int seatIndex;
  final int colorValue;
  final int ratingBefore;
  final int? ratingAfter;
  final int ratingDelta;
  final String result;
  final bool isDeleted;

  const OnlineHistoryPlayer({
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.seatIndex,
    required this.colorValue,
    required this.ratingBefore,
    this.ratingAfter,
    required this.ratingDelta,
    required this.result,
    this.isDeleted = false,
  });

  factory OnlineHistoryPlayer.fromJson(
    Map<String, dynamic> json, {
    String? username,
    String? avatarUrl,
  }) {
    final rawUserId = json['user_id'] as String?;
    final seatIndex = json['seat_index'] as int? ?? 0;
    final isDeleted = rawUserId == null || rawUserId.isEmpty;
    final cleanName = username?.trim();
    return OnlineHistoryPlayer(
      userId: isDeleted ? 'deleted-seat-$seatIndex' : rawUserId,
      username: isDeleted
          ? 'Deleted Player'
          : ((cleanName == null || cleanName.isEmpty) ? 'Opponent' : cleanName),
      avatarUrl: isDeleted ? null : avatarUrl,
      seatIndex: seatIndex,
      colorValue: _parseHexColorValue(json['color'] as String?),
      ratingBefore: json['rating_before'] as int? ?? 1200,
      ratingAfter: json['rating_after'] as int?,
      ratingDelta: json['rating_delta'] as int? ?? 0,
      result: (json['result'] as String?) ?? 'draw',
      isDeleted: isDeleted,
    );
  }
}

/// Non-board elimination event persisted on `public.matches.eliminations` so
/// 3–4 player custom room replays reconstruct accurately across timeouts,
/// disconnects, and resignations.
class OnlineHistoryElimination {
  final String userId;
  final int afterTurn;
  final String reason;
  final DateTime? at;

  const OnlineHistoryElimination({
    required this.userId,
    required this.afterTurn,
    required this.reason,
    this.at,
  });

  factory OnlineHistoryElimination.fromJson(Map<String, dynamic> json) {
    return OnlineHistoryElimination(
      userId: json['user_id'] as String? ?? '',
      afterTurn: (json['after_turn'] as num?)?.toInt() ?? 0,
      reason: json['reason'] as String? ?? 'timeout',
      at: json['at'] is String ? DateTime.tryParse(json['at'] as String) : null,
    );
  }
}

/// Completed online multiplayer match summary from `public.matches`.
class OnlineHistoryMatch {
  final String id;
  final String mode;
  final String? roomCode;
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
  final List<OnlineHistoryElimination> eliminations;

  const OnlineHistoryMatch({
    required this.id,
    required this.mode,
    this.roomCode,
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
    this.eliminations = const [],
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
          final rawUserId = row['user_id'] as String?;
          if (rawUserId == null || rawUserId.isEmpty) {
            return OnlineHistoryPlayer.fromJson(row);
          }
          final profile = profilesById[rawUserId];
          final embeddedUsername = (row['username'] as String?)?.trim();
          final embeddedAvatar = row['avatar_url'] as String?;
          final fallbackName =
              rawUserId == currentUserId ? 'You' : 'Opponent';
          return OnlineHistoryPlayer.fromJson(
            row,
            username: profile?.username ??
                ((embeddedUsername != null && embeddedUsername.isNotEmpty)
                    ? embeddedUsername
                    : fallbackName),
            avatarUrl: profile?.avatarUrl ?? embeddedAvatar,
          );
        }).toList()..sort((a, b) => a.seatIndex.compareTo(b.seatIndex));

    final rawElims = json['eliminations'];
    final parsedElims = rawElims is List
        ? rawElims
              .whereType<Map>()
              .map(
                (e) => OnlineHistoryElimination.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .where((e) => e.userId.isNotEmpty)
              .toList(growable: false)
        : const <OnlineHistoryElimination>[];

    return OnlineHistoryMatch(
      id: json['id'] as String,
      mode: (json['mode'] as String?) ?? 'ranked',
      roomCode: json['room_code'] as String?,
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
      eliminations: parsedElims,
    );
  }

  bool get isRanked => mode == 'ranked';
  bool get isCustomRoom => roomCode != null && roomCode!.isNotEmpty;
  bool get isMultiplayerRoom => players.length > 2;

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
    final others = opponentsOf(userId);
    return others.isNotEmpty ? others.first : null;
  }

  List<OnlineHistoryPlayer> opponentsOf(String? userId) {
    if (userId == null) {
      return players.length > 1 ? players.sublist(1) : const [];
    }
    return players.where((p) => p.userId != userId).toList(growable: false);
  }

  String resultFor(String? userId) {
    final mine = playerFor(userId);
    if (mine != null) return mine.result;
    if (winnerId == null) return 'draw';
    return winnerId == userId ? 'win' : 'loss';
  }

  /// Builds a [MatchConfig] so the game board and replay sheet can render this
  /// archived match identically to a live online game.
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
              colorValue: p.colorValue,
            ),
          )
          .toList(),
    );
  }
}

/// A single persisted move decoded from `public.match_replays`.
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

  /// Decodes a compact `[seat_index, row, col]` tuple from `public.match_replays`.
  /// `causedExplosion` is recomputed deterministically by `GameEngine.processMove`.
  factory OnlineHistoryMove.fromTuple(
    List<dynamic> tuple, {
    required int turnNumber,
    required String userId,
  }) {
    return OnlineHistoryMove(
      turnNumber: turnNumber,
      userId: userId,
      row: (tuple[1] as num).toInt(),
      col: (tuple[2] as num).toInt(),
      causedExplosion: false,
      playedAt: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}
