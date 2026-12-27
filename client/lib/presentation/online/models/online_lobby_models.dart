import 'package:material_ui/material_ui.dart';

import 'package:client/presentation/core/utils/color_utils.dart';

/// A player seated inside a pre-game custom room lobby.
class OnlineLobbyPlayer {
  final String userId;
  final String username;
  final int seatIndex;
  final Color color;
  final int rating;
  final bool isHost;

  const OnlineLobbyPlayer({
    required this.userId,
    required this.username,
    required this.seatIndex,
    required this.color,
    required this.rating,
    required this.isHost,
  });

  factory OnlineLobbyPlayer.fromJson(Map<String, dynamic> json) {
    final name = (json['username'] as String?)?.trim();
    return OnlineLobbyPlayer(
      userId: json['user_id'] as String,
      username: (name == null || name.isEmpty) ? 'Player' : name,
      seatIndex: json['seat_index'] as int? ?? 0,
      color: parseHexColor(json['color'] as String?),
      rating: json['rating'] as int? ?? 1200,
      isHost: json['is_host'] as bool? ?? false,
    );
  }
}

/// Authoritative pre-game custom room lobby snapshot from the Go backend.
class OnlineLobbySnapshot {
  final String code;
  final String hostId;
  final String mode;
  final int maxPlayers;
  final int rows;
  final int cols;
  final int turnSeconds;
  final List<OnlineLobbyPlayer> players;
  final int createdAtMs;
  final int expiresAtMs;

  const OnlineLobbySnapshot({
    required this.code,
    required this.hostId,
    required this.mode,
    required this.maxPlayers,
    required this.rows,
    required this.cols,
    required this.turnSeconds,
    required this.players,
    required this.createdAtMs,
    required this.expiresAtMs,
  });

  factory OnlineLobbySnapshot.fromJson(Map<String, dynamic> json) {
    return OnlineLobbySnapshot(
      code: json['code'] as String,
      hostId: json['host_id'] as String? ?? '',
      mode: json['mode'] as String? ?? 'casual',
      maxPlayers: json['max_players'] as int? ?? 2,
      rows: json['rows'] as int? ?? 9,
      cols: json['cols'] as int? ?? 6,
      turnSeconds: json['turn_seconds'] as int? ?? 30,
      players: (json['players'] as List<dynamic>? ?? const [])
          .map((p) => OnlineLobbyPlayer.fromJson(p as Map<String, dynamic>))
          .toList(),
      createdAtMs: json['created_at_ms'] as int? ?? 0,
      expiresAtMs: json['expires_at_ms'] as int? ?? 0,
    );
  }

  String get gridLabel => '$rows×$cols';
  bool get canStart => players.length >= 2;
  bool isHost(String? userId) => userId != null && userId == hostId;
}

enum OnlineLobbyPhase { idle, connecting, inLobby }

/// Immutable UI state for custom room creation, joining, and lobby waiting.
class OnlineLobbyState {
  final OnlineLobbyPhase phase;
  final String? myUserId;
  final OnlineLobbySnapshot? lobby;
  final String? errorMessage;
  final String? closedReason;

  const OnlineLobbyState({
    this.phase = OnlineLobbyPhase.idle,
    this.myUserId,
    this.lobby,
    this.errorMessage,
    this.closedReason,
  });

  bool get isHost => lobby?.isHost(myUserId) ?? false;

  OnlineLobbyState copyWith({
    OnlineLobbyPhase? phase,
    String? myUserId,
    OnlineLobbySnapshot? Function()? lobby,
    String? Function()? errorMessage,
    String? Function()? closedReason,
  }) {
    return OnlineLobbyState(
      phase: phase ?? this.phase,
      myUserId: myUserId ?? this.myUserId,
      lobby: lobby != null ? lobby() : this.lobby,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      closedReason: closedReason != null ? closedReason() : this.closedReason,
    );
  }
}
