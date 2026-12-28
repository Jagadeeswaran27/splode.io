import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/core/utils/app_logger.dart';
import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/online_history_models.dart';

/// Fetches completed online multiplayer matches and move logs directly from
/// Supabase (scoped by participant-only RLS policies) and deterministically
/// reconstructs board states for replay using [GameEngine].
class OnlineHistoryService {
  final SupabaseClient? _injectedClient;
  final SupabaseClient Function()? clientProvider;

  const OnlineHistoryService({
    SupabaseClient? client,
    this.clientProvider,
  }) : _injectedClient = client;

  SupabaseClient get _client =>
      _injectedClient ??
      (clientProvider != null ? clientProvider!() : Supabase.instance.client);

  /// Fetches a page of completed matches for [userId], newest first.
  Future<List<OnlineHistoryMatch>> fetchMatches({
    required String userId,
    int limit = 20,
    int offset = 0,
  }) async {
    final rows = await _client
        .from('matches')
        .select('''
          id,
          mode,
          room_code,
          rows,
          cols,
          turn_seconds,
          status,
          winner_id,
          end_reason,
          turn_count,
          eliminations,
          started_at,
          ended_at,
          match_players (
            match_id,
            user_id,
            seat_index,
            color,
            rating_before,
            rating_after,
            rating_delta,
            result
          )
        ''')
        .inFilter('status', const ['finished', 'abandoned'])
        .order('ended_at', ascending: false)
        .range(offset, offset + limit - 1);

    final matchRows = (rows as List<dynamic>).cast<Map<String, dynamic>>();
    if (matchRows.isEmpty) return const [];

    final userIds = <String>{};
    for (final row in matchRows) {
      final players = (row['match_players'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      for (final player in players) {
        final id = player['user_id'] as String?;
        if (id != null && id.isNotEmpty) {
          userIds.add(id);
        }
      }
    }

    final profilesById = await _fetchProfiles(userIds);

    return matchRows
        .map(
          (row) => OnlineHistoryMatch.fromJson(
            row,
            profilesById: profilesById,
            currentUserId: userId,
          ),
        )
        .toList();
  }

  /// Fetches all persisted moves for [matchId] in ascending turn order from
  /// `public.match_replays` (single primary-key lookup).
  Future<List<OnlineHistoryMove>> fetchMatchMoves(
    String matchId, {
    List<OnlineHistoryPlayer> players = const [],
  }) async {
    if (players.isEmpty) return const [];

    final replayRow = await _client
        .from('match_replays')
        .select('moves')
        .eq('match_id', matchId)
        .maybeSingle();

    if (replayRow == null) return const [];
    final rawMoves = replayRow['moves'];
    if (rawMoves is! List) return const [];
    return decodeReplayTuples(rawMoves, players);
  }

  /// Decodes compact `[seat_index, row, col]` tuples from `public.match_replays`
  /// into ordered [OnlineHistoryMove] entries using [players]' seat indices.
  static List<OnlineHistoryMove> decodeReplayTuples(
    List<dynamic> rawMoves,
    List<OnlineHistoryPlayer> players,
  ) {
    final userBySeat = <int, String>{
      for (final p in players) p.seatIndex: p.userId,
    };
    final decoded = <OnlineHistoryMove>[];
    for (int i = 0; i < rawMoves.length; i++) {
      final entry = rawMoves[i];
      if (entry is! List || entry.length < 3) continue;
      final seat = (entry[0] as num?)?.toInt();
      final userId = seat != null ? userBySeat[seat] : null;
      if (userId == null) continue;
      decoded.add(
        OnlineHistoryMove.fromTuple(
          entry,
          turnNumber: i + 1,
          userId: userId,
        ),
      );
    }
    return decoded;
  }

  /// Best-effort profile lookup; falls back cleanly if RLS hides peer rows.
  Future<Map<String, ({String username, String? avatarUrl})>> _fetchProfiles(
    Set<String> userIds,
  ) async {
    if (userIds.isEmpty) return const {};

    try {
      final rows = await _client
          .from('profiles')
          .select('id, username, avatar_url')
          .inFilter('id', userIds.toList());

      final map = <String, ({String username, String? avatarUrl})>{};
      for (final row in (rows as List<dynamic>).cast<Map<String, dynamic>>()) {
        final id = row['id'] as String?;
        final username = (row['username'] as String?)?.trim();
        if (id != null && username != null && username.isNotEmpty) {
          map[id] = (
            username: username,
            avatarUrl: row['avatar_url'] as String?,
          );
        }
      }
      return map;
    } catch (e, st) {
      AppLogger.warn(
        'OnlineHistoryService',
        'Profile lookup failed; falling back to default names',
        error: e,
        stackTrace: st,
      );
      return const {};
    }
  }

  /// Replays [moves] sequentially with [GameEngine.processMove], returning one
  /// settled [GameState] per turn (index 0 is always the empty initial board).
  static List<GameState> reconstructHistory(
    OnlineHistoryMatch match,
    List<OnlineHistoryMove> moves,
  ) {
    final sortedPlayers = List<OnlineHistoryPlayer>.from(match.players)
      ..sort((a, b) => a.seatIndex.compareTo(b.seatIndex));

    final playerIds = sortedPlayers.map((p) => p.userId).toList();
    if (playerIds.isEmpty) {
      return [GameEngine.createInitialState(match.rows, match.cols, const [])];
    }

    var current = GameEngine.createInitialState(
      match.rows,
      match.cols,
      playerIds,
    );
    final history = <GameState>[current];

    final sortedMoves = List<OnlineHistoryMove>.from(moves)
      ..sort((a, b) => a.turnNumber.compareTo(b.turnNumber));

    final elimsByTurn = <int, List<OnlineHistoryElimination>>{};
    for (final elim in match.eliminations) {
      elimsByTurn.putIfAbsent(elim.afterTurn, () => []).add(elim);
    }

    void applyEliminationsAt(int turn) {
      final events = elimsByTurn[turn];
      if (events == null) return;
      for (final elim in events) {
        if (current.isGameOver || current.isEliminated(elim.userId)) continue;
        final next = GameEngine.eliminatePlayer(current, elim.userId).copyWith(
          lastMove: () => null,
        );
        if (next != current) {
          current = next;
          history.add(current);
        }
      }
    }

    applyEliminationsAt(0);

    for (final move in sortedMoves) {
      if (current.isGameOver) break;
      if (current.currentPlayer != move.userId) break;
      final steps = GameEngine.processMove(
        current,
        move.row,
        move.col,
        move.userId,
      );
      if (steps.isEmpty) break;
      current = steps.last;
      history.add(current);
      applyEliminationsAt(current.turnCount);
    }

    return history;
  }
}
