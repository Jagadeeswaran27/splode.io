import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/ai_difficulty.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/match_config.dart';

/// Compact persisted move entry for VS Bot match replay (`{"p":0,"r":1,"c":2}`).
class BotMatchMove {
  final int playerIndex;
  final int row;
  final int col;

  const BotMatchMove({
    required this.playerIndex,
    required this.row,
    required this.col,
  });

  Map<String, dynamic> toJson() => {
    'p': playerIndex,
    'r': row,
    'c': col,
  };

  factory BotMatchMove.fromJson(Map<String, dynamic> json) => BotMatchMove(
    playerIndex: (json['p'] as num?)?.toInt() ?? 0,
    row: (json['r'] as num?)?.toInt() ?? 0,
    col: (json['c'] as num?)?.toInt() ?? 0,
  );
}

/// Extracts compact replay moves from a live match's [history] snapshots.
List<BotMatchMove> botMatchMovesFromHistory(
  List<GameState> history,
  MatchConfig config,
) {
  final moves = <BotMatchMove>[];
  for (final snap in history) {
    final last = snap.lastMove;
    if (last == null) continue;
    final idx = config.players.indexWhere((p) => p.id == last.playerId);
    if (idx < 0) continue;
    moves.add(BotMatchMove(playerIndex: idx, row: last.row, col: last.col));
  }
  return moves;
}

class BotMatchRecord {
  final String? id;
  final String difficulty;
  final String result; // 'win', 'loss', 'draw'
  final DateTime playedAt;
  final int? rows;
  final int? cols;
  final bool isRanked;
  final int bpDelta;
  final int turnCount;
  final List<BotMatchMove> moves;

  BotMatchRecord({
    this.id,
    required this.difficulty,
    required this.result,
    required this.playedAt,
    this.rows,
    this.cols,
    this.isRanked = false,
    this.bpDelta = 0,
    this.turnCount = 0,
    this.moves = const [],
  });

  bool get hasReplay =>
      rows != null &&
      cols != null &&
      (moves.isNotEmpty || (id != null && id!.isNotEmpty && turnCount > 0));

  BotMatchRecord copyWith({List<BotMatchMove>? moves}) => BotMatchRecord(
    id: id,
    difficulty: difficulty,
    result: result,
    playedAt: playedAt,
    rows: rows,
    cols: cols,
    isRanked: isRanked,
    bpDelta: bpDelta,
    turnCount: turnCount,
    moves: moves ?? this.moves,
  );

  String get boardLabel => (rows != null && cols != null) ? '$rows×$cols' : '';

  String get formattedDifficulty => difficulty
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((e) => e[0].toUpperCase() + e.substring(1))
      .join(' ');

  String get displayBotName => switch (difficulty) {
    'easy' => 'Chaos Bot',
    'medium' => 'Greedy Bot',
    'hard' => 'Tactician Bot',
    'expert' => 'Grandmaster Bot',
    _ => '$formattedDifficulty Bot',
  };

  /// Rebuilds a [MatchConfig] matching standard VS Bot seats so replay widgets
  /// render identically to a live bot match.
  MatchConfig toMatchConfig() {
    final aiDiff = AiDifficulty.values.where((d) => d.name == difficulty);
    final resolvedDifficulty = aiDiff.isNotEmpty
        ? aiDiff.first
        : AiDifficulty.easy;
    return MatchConfig(
      rows: rows ?? 9,
      cols: cols ?? 6,
      isRanked: isRanked,
      players: [
        const PlayerConfig(id: 'p1', name: 'You', colorValue: 0xFFD4A44C),
        PlayerConfig(
          id: 'p2',
          name: displayBotName,
          colorValue: resolvedDifficulty.colorValue,
          isAi: true,
          aiDifficulty: resolvedDifficulty,
        ),
      ],
    );
  }

  /// Deterministically reconstructs every board snapshot from [moves].
  List<GameState> reconstructHistory() {
    final r = rows;
    final c = cols;
    if (r == null || c == null) return const [];

    final config = toMatchConfig();
    final playerIds = config.players.map((p) => p.id).toList(growable: false);
    var current = GameEngine.createInitialState(r, c, playerIds);
    final history = <GameState>[current];

    for (final move in moves) {
      if (move.playerIndex < 0 || move.playerIndex >= playerIds.length) break;
      final playerId = playerIds[move.playerIndex];
      if (current.isGameOver ||
          current.currentPlayer != playerId ||
          !GameEngine.isValidMove(current, move.row, move.col, playerId)) {
        break;
      }
      final steps = GameEngine.processMove(current, move.row, move.col, playerId);
      if (steps.isEmpty) break;
      current = steps.last;
      history.add(current);
    }

    return history;
  }

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'difficulty': difficulty,
    'result': result,
    'played_at': playedAt.toIso8601String(),
    'rows': rows,
    'cols': cols,
    'is_ranked': isRanked,
    'bp_delta': bpDelta,
    'turn_count': turnCount,
    'moves': moves.map((m) => m.toJson()).toList(),
  };

  factory BotMatchRecord.fromJson(Map<String, dynamic> json) {
    final rawMoves = json['moves'];
    final parsedMoves = rawMoves is List
        ? rawMoves
              .whereType<Map>()
              .map((m) => BotMatchMove.fromJson(Map<String, dynamic>.from(m)))
              .toList(growable: false)
        : const <BotMatchMove>[];

    return BotMatchRecord(
      id: json['id']?.toString(),
      difficulty: json['difficulty'] as String? ?? 'easy',
      result: json['result'] as String? ?? 'draw',
      playedAt: DateTime.parse(json['played_at'] as String),
      rows: (json['rows'] as num?)?.toInt(),
      cols: (json['cols'] as num?)?.toInt(),
      isRanked: json['is_ranked'] as bool? ?? false,
      bpDelta: (json['bp_delta'] as num?)?.toInt() ?? 0,
      turnCount: (json['turn_count'] as num?)?.toInt() ?? parsedMoves.length,
      moves: parsedMoves,
    );
  }
}

class BotHistoryService {
  static const String _key = 'offline_bot_matches';

  Future<void> saveOfflineMatch(BotMatchRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final records = await getUnsyncedMatches();
    records.add(record);

    final String jsonString = jsonEncode(
      records.map((r) => r.toJson()).toList(),
    );
    await prefs.setString(_key, jsonString);
  }

  Future<List<BotMatchRecord>> getUnsyncedMatches() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_key);
    if (jsonString == null) return [];

    final List<dynamic> jsonList = jsonDecode(jsonString);
    return jsonList
        .whereType<Map>()
        .map((json) => BotMatchRecord.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  Future<void> clearSyncedMatches() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
