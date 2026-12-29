import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/archive_filters.dart';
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

  /// Fetches a page of completed matches for [userId], newest first, using
  /// `public.get_online_match_history` (single round-trip with search, filters,
  /// embedded player profiles, and keyset cursor pagination).
  Future<List<OnlineHistoryMatch>> fetchMatches({
    required String userId,
    int limit = 20,
    int offset = 0,
    OnlineHistoryFilter filter = const OnlineHistoryFilter(),
    DateTime? cursorEndedAt,
    String? cursorId,
  }) async {
    final range = filter.resolveDateRange();
    final rows = await _client.rpc(
      'get_online_match_history',
      params: {
        'p_limit': limit,
        'p_offset': offset,
        'p_type': filter.type.rpcValue,
        'p_result': filter.result.value,
        'p_search':
            filter.normalizedQuery.isNotEmpty ? filter.normalizedQuery : null,
        'p_cursor_ended_at': cursorEndedAt?.toUtc().toIso8601String(),
        'p_cursor_id': cursorId,
        'p_from': range.from?.toIso8601String(),
        'p_to': range.to?.toIso8601String(),
      },
    );

    if (rows is! List || rows.isEmpty) return const [];
    final matchRows = rows
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList(growable: false);

    return matchRows
        .map(
          (row) => OnlineHistoryMatch.fromJson(
            row,
            profilesById: const {},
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
