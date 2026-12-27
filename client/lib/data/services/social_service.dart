import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/domain/models/social_models.dart';

/// Supabase RPC wrapper for Phase 1 in-app friends management.
///
/// Requires explicit [clientProvider] injection so callers and tests never rely
/// on `Supabase.instance` directly.
class SocialService {
  final SupabaseClient Function() clientProvider;

  const SocialService({required this.clientProvider});

  SupabaseClient get _client => clientProvider();

  Future<SocialSnapshot> fetchSnapshot() async {
    final result = await _client.rpc('get_social_snapshot');
    if (result is Map<String, dynamic>) {
      return SocialSnapshot.fromJson(result);
    }
    if (result is Map) {
      return SocialSnapshot.fromJson(Map<String, dynamic>.from(result));
    }
    return const SocialSnapshot();
  }

  Future<List<PlayerSearchResult>> searchPlayers(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];

    final result = await _client.rpc(
      'search_players',
      params: {'p_query': trimmed},
    );
    if (result is! List) return const [];

    return result
        .whereType<Map>()
        .map((e) => PlayerSearchResult.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  /// Sends a friend request. Returns `'pending'` or `'accepted'` (mutual match).
  Future<String> sendFriendRequest(String targetUserId) async {
    final result = await _client.rpc(
      'send_friend_request',
      params: {'p_target_id': targetUserId},
    );
    return result as String? ?? 'pending';
  }

  Future<String> respondFriendRequest({
    required String friendshipId,
    required bool accept,
  }) async {
    final result = await _client.rpc(
      'respond_friend_request',
      params: {'p_friendship_id': friendshipId, 'p_accept': accept},
    );
    return result as String? ?? (accept ? 'accepted' : 'declined');
  }

  Future<void> cancelFriendRequest(String friendshipId) async {
    await _client.rpc(
      'cancel_friend_request',
      params: {'p_friendship_id': friendshipId},
    );
  }

  Future<void> removeFriend(String friendUserId) async {
    await _client.rpc(
      'remove_friend',
      params: {'p_friend_id': friendUserId},
    );
  }

  Future<void> blockUser(String targetUserId) async {
    await _client.rpc('block_user', params: {'p_target_id': targetUserId});
  }

  Future<void> unblockUser(String targetUserId) async {
    await _client.rpc('unblock_user', params: {'p_target_id': targetUserId});
  }

  Future<FriendH2hStats> fetchFriendH2hStats(String friendUserId) async {
    final result = await _client.rpc(
      'get_friend_h2h_stats',
      params: {'p_friend_id': friendUserId},
    );
    if (result is Map<String, dynamic>) {
      return FriendH2hStats.fromJson(result);
    }
    if (result is Map) {
      return FriendH2hStats.fromJson(Map<String, dynamic>.from(result));
    }
    return const FriendH2hStats();
  }

  Future<List<FriendLeaderboardEntry>> fetchFriendsLeaderboard() async {
    final result = await _client.rpc('get_friends_leaderboard');
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map(
          (e) => FriendLeaderboardEntry.fromJson(Map<String, dynamic>.from(e)),
        )
        .toList(growable: false);
  }

  /// Subscribes to realtime Postgres changes on `public.friendships` for
  /// [userId]. Returns a cancel callback that unsubscribes and removes the channel.
  void Function()? subscribeToFriendships({
    required String userId,
    required void Function() onChange,
    required void Function(String? deletedFriendshipId) onDelete,
  }) {
    final channel = _client.channel('friendships:$userId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'friendships',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'addressee_id',
            value: userId,
          ),
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'friendships',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'requester_id',
            value: userId,
          ),
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'friendships',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'addressee_id',
            value: userId,
          ),
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'friendships',
          callback: (payload) => onDelete(payload.oldRecord['id'] as String?),
        )
        .subscribe();

    return () => _client.removeChannel(channel);
  }
}
