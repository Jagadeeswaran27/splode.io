import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:client/data/services/online_ws_service.dart';

void main() {
  late HttpServer server;
  late String wsUrl;
  Uri? lastRequestUri;
  WebSocket? serverSocket;
  final receivedByServer = <String>[];
  late Completer<void> serverConnected;

  setUp(() async {
    receivedByServer.clear();
    lastRequestUri = null;
    serverSocket = null;
    serverConnected = Completer<void>();

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    wsUrl = 'ws://127.0.0.1:${server.port}/ws?v=1';

    server.listen((req) async {
      lastRequestUri = req.uri;
      final socket = await WebSocketTransformer.upgrade(req);
      serverSocket = socket;
      if (!serverConnected.isCompleted) {
        serverConnected.complete();
      }
      socket.listen((data) {
        if (data is String) {
          receivedByServer.add(data);
        }
      });
    });
  });

  tearDown(() async {
    await serverSocket?.close();
    await server.close(force: true);
  });

  test('connect attaches token while preserving existing query params', () async {
    final service = OnlineWsService();
    addTearDown(service.dispose);

    await service.connect(wsBaseUrl: wsUrl, accessToken: 'tok-123');
    await serverConnected.future;

    expect(service.isConnected, isTrue);
    expect(lastRequestUri?.path, '/ws');
    expect(lastRequestUri?.queryParameters['v'], '1');
    expect(lastRequestUri?.queryParameters['token'], 'tok-123');
  });

  test('parses valid events and ignores binary or malformed frames', () async {
    final service = OnlineWsService();
    addTearDown(service.dispose);

    final events = <OnlineWsEvent>[];
    final sub = service.events.listen(events.add);
    addTearDown(sub.cancel);

    await service.connect(wsBaseUrl: wsUrl, accessToken: 'tok-abc');
    await serverConnected.future;

    serverSocket!.add([1, 2, 3]);
    serverSocket!.add('{not valid json');
    serverSocket!.add(jsonEncode({'type': 'queue.status', 'payload': 'bad'}));
    serverSocket!.add(
      jsonEncode({
        'type': 'match.found',
        'payload': {'match_id': 'm-42'},
      }),
    );

    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(events, hasLength(2));
    expect(events[0].type, 'queue.status');
    expect(events[0].payload, isEmpty);
    expect(events[1].type, 'match.found');
    expect(events[1].payload, {'match_id': 'm-42'});
  });

  test('helper senders encode expected envelopes and no-op when disconnected',
      () async {
    final service = OnlineWsService();
    addTearDown(service.dispose);

    // Safe no-op before connecting.
    service.cancelQueue();
    expect(receivedByServer, isEmpty);

    await service.connect(wsBaseUrl: wsUrl, accessToken: 'tok-send');
    await serverConnected.future;

    service.joinQueue(mode: 'ranked', rows: 9, cols: 6, turnSeconds: 30);
    service.cancelQueue();
    service.sendMove(matchId: 'm-1', row: 2, col: 3, turnNumber: 5);
    service.resign('m-1');

    await Future<void>.delayed(const Duration(milliseconds: 50));

    final decoded = receivedByServer
        .map((raw) => jsonDecode(raw) as Map<String, dynamic>)
        .toList();

    expect(decoded, [
      {
        'type': 'queue.join',
        'payload': {
          'mode': 'ranked',
          'rows': 9,
          'cols': 6,
          'turn_seconds': 30,
        },
      },
      {'type': 'queue.cancel'},
      {
        'type': 'match.move',
        'payload': {
          'match_id': 'm-1',
          'row': 2,
          'col': 3,
          'turn_number': 5,
        },
      },
      {
        'type': 'match.resign',
        'payload': {'match_id': 'm-1'},
      },
    ]);
  });

  test('disconnect clears connected state and server close triggers onDone',
      () async {
    final service = OnlineWsService();
    addTearDown(service.dispose);

    final doneCompleter = Completer<void>();
    await service.connect(
      wsBaseUrl: wsUrl,
      accessToken: 'tok-done',
      onDone: () {
        if (!doneCompleter.isCompleted) doneCompleter.complete();
      },
    );
    await serverConnected.future;
    expect(service.isConnected, isTrue);

    await serverSocket!.close();
    await doneCompleter.future.timeout(const Duration(seconds: 2));
    expect(service.isConnected, isFalse);

    // Explicit disconnect remains safe and idempotent.
    await service.disconnect();
    expect(service.isConnected, isFalse);
  });
}
