/// Relationship between the signed-in player and another player.
enum FriendRelation {
  none,
  friends,
  incomingPending,
  outgoingPending;

  static FriendRelation fromApi(String? value) {
    return switch (value) {
      'friends' => FriendRelation.friends,
      'incoming_pending' => FriendRelation.incomingPending,
      'outgoing_pending' => FriendRelation.outgoingPending,
      _ => FriendRelation.none,
    };
  }
}

/// Formats a raw 6-character friend code (e.g. `K7M9P2`) for display (`SPL-K7M9P2`).
String formatFriendCode(String code) {
  final clean = code.trim().toUpperCase();
  if (clean.length != 6) return clean;
  return 'SPL-$clean';
}

/// Accepted friend row returned by `get_social_snapshot`.
class FriendEntry {
  final String friendshipId;
  final String userId;
  final String username;
  final String? avatarUrl;
  final int blastPoints;
  final int totalWins;
  final int totalLosses;
  final bool isGuest;
  final DateTime since;
  final DateTime? lastSeenAt;

  const FriendEntry({
    required this.friendshipId,
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.blastPoints,
    required this.totalWins,
    required this.totalLosses,
    required this.isGuest,
    required this.since,
    this.lastSeenAt,
  });

  factory FriendEntry.fromJson(Map<String, dynamic> json) {
    final rawLastSeen = json['last_seen_at'] as String?;
    return FriendEntry(
      friendshipId: json['friendship_id'] as String,
      userId: json['user_id'] as String,
      username: (json['username'] as String?)?.trim().isNotEmpty == true
          ? (json['username'] as String).trim()
          : 'Player',
      avatarUrl: json['avatar_url'] as String?,
      blastPoints: json['blast_points'] as int? ?? 1200,
      totalWins: json['total_wins'] as int? ?? 0,
      totalLosses: json['total_losses'] as int? ?? 0,
      isGuest: json['is_guest'] as bool? ?? false,
      since: json['since'] != null
          ? DateTime.parse(json['since'] as String)
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      lastSeenAt: rawLastSeen != null && rawLastSeen.isNotEmpty
          ? DateTime.tryParse(rawLastSeen)
          : null,
    );
  }
}

/// Pending incoming or outgoing friend request row.
class FriendRequestEntry {
  final String friendshipId;
  final String userId;
  final String username;
  final String? avatarUrl;
  final int blastPoints;
  final bool isGuest;
  final DateTime createdAt;

  const FriendRequestEntry({
    required this.friendshipId,
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.blastPoints,
    required this.isGuest,
    required this.createdAt,
  });

  factory FriendRequestEntry.fromJson(Map<String, dynamic> json) {
    return FriendRequestEntry(
      friendshipId: json['friendship_id'] as String,
      userId: json['user_id'] as String,
      username: (json['username'] as String?)?.trim().isNotEmpty == true
          ? (json['username'] as String).trim()
          : 'Player',
      avatarUrl: json['avatar_url'] as String?,
      blastPoints: json['blast_points'] as int? ?? 1200,
      isGuest: json['is_guest'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// Blocked player row visible only to the player who initiated the block.
class BlockedUserEntry {
  final String userId;
  final String username;
  final String? avatarUrl;
  final DateTime blockedAt;

  const BlockedUserEntry({
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.blockedAt,
  });

  factory BlockedUserEntry.fromJson(Map<String, dynamic> json) {
    return BlockedUserEntry(
      userId: json['user_id'] as String,
      username: (json['username'] as String?)?.trim().isNotEmpty == true
          ? (json['username'] as String).trim()
          : 'Player',
      avatarUrl: json['avatar_url'] as String?,
      blockedAt: json['blocked_at'] != null
          ? DateTime.parse(json['blocked_at'] as String)
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// Player row returned by `search_players`.
class PlayerSearchResult {
  final String userId;
  final String username;
  final String? avatarUrl;
  final int blastPoints;
  final bool isGuest;
  final FriendRelation relation;
  final String? friendshipId;

  const PlayerSearchResult({
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.blastPoints,
    required this.isGuest,
    required this.relation,
    this.friendshipId,
  });

  factory PlayerSearchResult.fromJson(Map<String, dynamic> json) {
    return PlayerSearchResult(
      userId: json['user_id'] as String,
      username: (json['username'] as String?)?.trim().isNotEmpty == true
          ? (json['username'] as String).trim()
          : 'Player',
      avatarUrl: json['avatar_url'] as String?,
      blastPoints: json['blast_points'] as int? ?? 1200,
      isGuest: json['is_guest'] as bool? ?? false,
      relation: FriendRelation.fromApi(json['relation'] as String?),
      friendshipId: json['friendship_id'] as String?,
    );
  }
}

/// Complete social overview snapshot returned by `get_social_snapshot`.
class SocialSnapshot {
  final String myFriendCode;
  final List<FriendEntry> friends;
  final List<FriendRequestEntry> incomingRequests;
  final List<FriendRequestEntry> outgoingRequests;
  final List<BlockedUserEntry> blockedUsers;

  const SocialSnapshot({
    this.myFriendCode = '',
    this.friends = const [],
    this.incomingRequests = const [],
    this.outgoingRequests = const [],
    this.blockedUsers = const [],
  });

  factory SocialSnapshot.fromJson(Map<String, dynamic> json) {
    List<T> parseList<T>(
      String key,
      T Function(Map<String, dynamic>) mapper,
    ) {
      final raw = json[key] as List<dynamic>? ?? const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(mapper)
          .toList(growable: false);
    }

    return SocialSnapshot(
      myFriendCode: (json['my_friend_code'] as String?)?.trim() ?? '',
      friends: parseList('friends', FriendEntry.fromJson),
      incomingRequests: parseList(
        'incoming_requests',
        FriendRequestEntry.fromJson,
      ),
      outgoingRequests: parseList(
        'outgoing_requests',
        FriendRequestEntry.fromJson,
      ),
      blockedUsers: parseList('blocked_users', BlockedUserEntry.fromJson),
    );
  }

  String get displayFriendCode => formatFriendCode(myFriendCode);

  /// Current relationship with [userId] based on this snapshot.
  FriendRelation relationFor(String userId) {
    if (friends.any((f) => f.userId == userId)) {
      return FriendRelation.friends;
    }
    if (incomingRequests.any((r) => r.userId == userId)) {
      return FriendRelation.incomingPending;
    }
    if (outgoingRequests.any((r) => r.userId == userId)) {
      return FriendRelation.outgoingPending;
    }
    return FriendRelation.none;
  }

  /// Returns whether [userId] is currently blocked by the signed-in user.
  bool isBlocked(String userId) => blockedUsers.any((b) => b.userId == userId);

  /// Returns whether [friendshipId] belongs to any friend or pending request
  /// currently in this snapshot (used to filter realtime DELETE events).
  bool containsFriendshipId(String friendshipId) {
    return friends.any((f) => f.friendshipId == friendshipId) ||
        incomingRequests.any((r) => r.friendshipId == friendshipId) ||
        outgoingRequests.any((r) => r.friendshipId == friendshipId);
  }

  /// Friendship ID for an existing friend or pending request with [userId].
  String? friendshipIdFor(String userId) {
    for (final f in friends) {
      if (f.userId == userId) return f.friendshipId;
    }
    for (final r in incomingRequests) {
      if (r.userId == userId) return r.friendshipId;
    }
    for (final r in outgoingRequests) {
      if (r.userId == userId) return r.friendshipId;
    }
    return null;
  }
}

/// Head-to-head online match record against an accepted friend.
class FriendH2hStats {
  final int wins;
  final int losses;
  final int draws;
  final int totalMatches;
  final int rankedWins;
  final int rankedLosses;
  final int rankedDraws;
  final DateTime? lastPlayedAt;
  final String? lastResult;

  const FriendH2hStats({
    this.wins = 0,
    this.losses = 0,
    this.draws = 0,
    this.totalMatches = 0,
    this.rankedWins = 0,
    this.rankedLosses = 0,
    this.rankedDraws = 0,
    this.lastPlayedAt,
    this.lastResult,
  });

  factory FriendH2hStats.fromJson(Map<String, dynamic> json) {
    final wins = json['wins'] as int? ?? 0;
    final losses = json['losses'] as int? ?? 0;
    final draws = json['draws'] as int? ?? 0;
    return FriendH2hStats(
      wins: wins,
      losses: losses,
      draws: draws,
      totalMatches: json['total_matches'] as int? ?? (wins + losses + draws),
      rankedWins: json['ranked_wins'] as int? ?? 0,
      rankedLosses: json['ranked_losses'] as int? ?? 0,
      rankedDraws: json['ranked_draws'] as int? ?? 0,
      lastPlayedAt: json['last_played_at'] != null
          ? DateTime.parse(json['last_played_at'] as String)
          : null,
      lastResult: json['last_result'] as String?,
    );
  }

  double get winRate => totalMatches == 0 ? 0.0 : wins / totalMatches;
}

/// A row in the Friends Leaderboard sorted by Blast Points (BP).
class FriendLeaderboardEntry {
  final int rank;
  final String userId;
  final String username;
  final String? avatarUrl;
  final int blastPoints;
  final int totalWins;
  final int totalLosses;
  final bool isGuest;
  final bool isMe;
  final int h2hWins;
  final int h2hLosses;
  final int h2hDraws;

  const FriendLeaderboardEntry({
    required this.rank,
    required this.userId,
    required this.username,
    this.avatarUrl,
    required this.blastPoints,
    required this.totalWins,
    required this.totalLosses,
    required this.isGuest,
    required this.isMe,
    this.h2hWins = 0,
    this.h2hLosses = 0,
    this.h2hDraws = 0,
  });

  factory FriendLeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return FriendLeaderboardEntry(
      rank: json['rank'] as int? ?? 1,
      userId: json['user_id'] as String,
      username: (json['username'] as String?)?.trim().isNotEmpty == true
          ? (json['username'] as String).trim()
          : 'Player',
      avatarUrl: json['avatar_url'] as String?,
      blastPoints: json['blast_points'] as int? ?? 1200,
      totalWins: json['total_wins'] as int? ?? 0,
      totalLosses: json['total_losses'] as int? ?? 0,
      isGuest: json['is_guest'] as bool? ?? false,
      isMe: json['is_me'] as bool? ?? false,
      h2hWins: json['h2h_wins'] as int? ?? 0,
      h2hLosses: json['h2h_losses'] as int? ?? 0,
      h2hDraws: json['h2h_draws'] as int? ?? 0,
    );
  }

  bool get hasH2h => (h2hWins + h2hLosses + h2hDraws) > 0;

  String get h2hLabel => h2hDraws > 0
      ? '$h2hWins–$h2hLosses–$h2hDraws'
      : '$h2hWins–$h2hLosses';
}

/// Real-time friend presence status reported by the Go WebSocket hub.
enum FriendPresenceStatus {
  offline,
  online,
  inMatch;

  static FriendPresenceStatus fromApi(String? value) {
    return switch (value) {
      'online' => FriendPresenceStatus.online,
      'in_match' => FriendPresenceStatus.inMatch,
      _ => FriendPresenceStatus.offline,
    };
  }
}

/// Incoming casual friend challenge pushed via `challenge.incoming`.
class ChallengeInvite {
  final String challengeId;
  final String fromUserId;
  final String fromUsername;
  final int fromRating;
  final int rows;
  final int cols;
  final int turnSeconds;
  final int expiresAtMs;

  const ChallengeInvite({
    required this.challengeId,
    required this.fromUserId,
    required this.fromUsername,
    required this.fromRating,
    required this.rows,
    required this.cols,
    required this.turnSeconds,
    required this.expiresAtMs,
  });

  factory ChallengeInvite.fromJson(Map<String, dynamic> json) {
    final name = (json['from_username'] as String?)?.trim();
    return ChallengeInvite(
      challengeId: json['challenge_id'] as String? ?? '',
      fromUserId: json['from_user_id'] as String? ?? '',
      fromUsername: (name == null || name.isEmpty) ? 'Friend' : name,
      fromRating: json['from_rating'] as int? ?? 1200,
      rows: json['rows'] as int? ?? 9,
      cols: json['cols'] as int? ?? 6,
      turnSeconds: json['turn_seconds'] as int? ?? 30,
      expiresAtMs: json['expires_at_ms'] as int? ?? 0,
    );
  }

  String get boardLabel => '$rows×$cols';
}

/// Pending outgoing casual friend challenge confirmed via `challenge.sent`.
class OutgoingChallenge {
  final String challengeId;
  final String targetUserId;
  final int rows;
  final int cols;
  final int turnSeconds;
  final int expiresAtMs;

  const OutgoingChallenge({
    required this.challengeId,
    required this.targetUserId,
    required this.rows,
    required this.cols,
    required this.turnSeconds,
    required this.expiresAtMs,
  });

  factory OutgoingChallenge.fromJson(Map<String, dynamic> json) {
    return OutgoingChallenge(
      challengeId: json['challenge_id'] as String? ?? '',
      targetUserId: json['target_user_id'] as String? ?? '',
      rows: json['rows'] as int? ?? 9,
      cols: json['cols'] as int? ?? 6,
      turnSeconds: json['turn_seconds'] as int? ?? 30,
      expiresAtMs: json['expires_at_ms'] as int? ?? 0,
    );
  }
}
