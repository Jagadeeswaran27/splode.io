import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:client/core/utils/app_logger.dart';

/// Parsed JSON envelope received from the Go WebSocket server.
class OnlineWsEvent {
  final String type;
  final Map<String, dynamic> payload;

  const OnlineWsEvent({required this.type, required this.payload});
}

/// Manages a single authenticated WebSocket connection to the Splode Go backend.
class OnlineWsService {
  static const int closeCodeSessionReplaced = 4001;
  static const int closeCodeAccountDeleted = 4002;
  static const String sessionReplacedReason = 'replaced by new session';
  static const String accountDeletedReason = 'account deleted';

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  final _eventsController = StreamController<OnlineWsEvent>.broadcast();
  int? _lastCloseCode;
  String? _lastCloseReason;

  Stream<OnlineWsEvent> get events => _eventsController.stream;
  bool get isConnected => _channel != null;
  int? get lastCloseCode => _lastCloseCode;
  String? get lastCloseReason => _lastCloseReason;
  bool get wasReplacedByAnotherSession =>
      _lastCloseCode == closeCodeSessionReplaced ||
      _lastCloseReason == sessionReplacedReason;
  bool get wasAccountDeleted =>
      _lastCloseCode == closeCodeAccountDeleted ||
      _lastCloseReason == accountDeletedReason;

  Future<void> connect({
    required String wsBaseUrl,
    required String accessToken,
    void Function(Object error)? onError,
    void Function()? onDone,
  }) async {
    await disconnect();
    _lastCloseCode = null;
    _lastCloseReason = null;

    final baseUri = Uri.parse(wsBaseUrl);
    final uri = baseUri.replace(
      queryParameters: {
        ...baseUri.queryParameters,
        'token': accessToken,
      },
    );

    final channel = WebSocketChannel.connect(uri);
    await channel.ready;
    _channel = channel;

    _subscription = channel.stream.listen(
      (raw) {
        if (raw is! String) return;
        try {
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          final type = decoded['type'] as String? ?? '';
          final payload = decoded['payload'] is Map<String, dynamic>
              ? decoded['payload'] as Map<String, dynamic>
              : <String, dynamic>{};
          _eventsController.add(OnlineWsEvent(type: type, payload: payload));
        } catch (e, st) {
          AppLogger.warn(
            'OnlineWsService',
            'Ignoring malformed WebSocket frame',
            error: e,
            stackTrace: st,
          );
        }
      },
      onError: (Object err) {
        onError?.call(err);
      },
      onDone: () {
        _lastCloseCode = channel.closeCode;
        _lastCloseReason = channel.closeReason;
        _channel = null;
        _subscription = null;
        onDone?.call();
      },
    );
  }

  void send(String type, [Map<String, dynamic>? payload]) {
    final channel = _channel;
    if (channel == null) return;
    final envelope = <String, dynamic>{
      'type': type,
      'payload': ?payload,
    };
    channel.sink.add(jsonEncode(envelope));
  }

  void joinQueue({
    required String mode,
    required int rows,
    required int cols,
    required int turnSeconds,
  }) {
    send('queue.join', {
      'mode': mode,
      'rows': rows,
      'cols': cols,
      'turn_seconds': turnSeconds,
    });
  }

  void cancelQueue() => send('queue.cancel');

  void sendMove({
    required String matchId,
    required int row,
    required int col,
    required int turnNumber,
  }) {
    send('match.move', {
      'match_id': matchId,
      'row': row,
      'col': col,
      'turn_number': turnNumber,
    });
  }

  void resign(String matchId) => send('match.resign', {'match_id': matchId});

  void createRoom({
    required int maxPlayers,
    required int rows,
    required int cols,
    required int turnSeconds,
  }) {
    send('room.create', {
      'mode': 'casual',
      'max_players': maxPlayers,
      'rows': rows,
      'cols': cols,
      'turn_seconds': turnSeconds,
    });
  }

  void joinRoom(String code) => send('room.join', {'code': code.trim()});

  void leaveRoom() => send('room.leave');

  void startRoom(String code) => send('room.start', {'code': code.trim()});

  void subscribePresence() => send('presence.subscribe');

  void sendChallenge({
    required String targetUserId,
    required int rows,
    required int cols,
    required int turnSeconds,
  }) {
    send('challenge.send', {
      'target_user_id': targetUserId,
      'rows': rows,
      'cols': cols,
      'turn_seconds': turnSeconds,
    });
  }

  void respondChallenge({
    required String challengeId,
    required bool accept,
  }) {
    send('challenge.respond', {
      'challenge_id': challengeId,
      'accept': accept,
    });
  }

  void cancelChallenge(String challengeId) {
    send('challenge.cancel', {'challenge_id': challengeId});
  }

  void sendEmote({
    required String matchId,
    required String emoteId,
  }) {
    send('match.emote', {
      'match_id': matchId,
      'emote_id': emoteId,
    });
  }

  Future<void> disconnect() async {
    await _subscription?.cancel();
    _subscription = null;
    await _channel?.sink.close();
    _channel = null;
  }

  Future<void> dispose() async {
    await disconnect();
    await _eventsController.close();
  }
}
