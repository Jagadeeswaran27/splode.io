/// Predefined in-match quick emotes (matches the Go server allow-list).
enum MatchEmote {
  boom(id: 'boom', emoji: '💥', label: 'BOOM!'),
  sweat(id: 'sweat', emoji: '😅', label: 'Sweating...'),
  mindBlown(id: 'mind_blown', emoji: '🤯', label: 'Big Brain'),
  rip(id: 'rip', emoji: '💀', label: 'GG RIP'),
  popcorn(id: 'popcorn', emoji: '🍿', label: 'Watch This'),
  sus(id: 'sus', emoji: '🤨', label: 'Really?'),
  crown(id: 'crown', emoji: '👑', label: 'Too Easy'),
  hurry(id: 'hurry', emoji: '⏰', label: 'Tick Tock');

  final String id;
  final String emoji;
  final String label;

  const MatchEmote({
    required this.id,
    required this.emoji,
    required this.label,
  });

  static MatchEmote? fromId(String? id) {
    if (id == null) return null;
    for (final emote in MatchEmote.values) {
      if (emote.id == id) return emote;
    }
    return null;
  }
}

/// Ephemeral emote currently popping out from a player card.
class ActiveEmoteEvent {
  final int seq;
  final String matchId;
  final String userId;
  final MatchEmote emote;

  const ActiveEmoteEvent({
    required this.seq,
    required this.matchId,
    required this.userId,
    required this.emote,
  });
}
