import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/online_history_models.dart';
import 'package:client/presentation/online/providers/online_history_provider.dart';
import 'package:client/presentation/online/widgets/online_history_list.dart';

class _FakeOnlineHistoryNotifier extends OnlineHistoryNotifier {
  final OnlineHistoryListState _initial;
  int loadMoreCalls = 0;

  _FakeOnlineHistoryNotifier(this._initial);

  @override
  OnlineHistoryListState build() => _initial;

  @override
  Future<void> loadInitial() async {}

  @override
  Future<void> loadMore() async {
    loadMoreCalls++;
  }
}

OnlineHistoryMatch _match({
  required String id,
  required String mode,
  required String result,
  required int delta,
  String opponent = 'VeryLongOpponentNameForNarrowScreens',
}) {
  return OnlineHistoryMatch(
    id: id,
    mode: mode,
    rows: 9,
    cols: 6,
    turnSeconds: 30,
    status: 'finished',
    winnerId: result == 'win' ? 'u1' : 'u2',
    endReason: 'elimination',
    turnCount: 14,
    startedAt: DateTime.utc(2026, 12, 25, 10, 0),
    endedAt: DateTime.utc(2026, 12, 25, 10, 4),
    players: [
      OnlineHistoryPlayer(
        userId: 'u1',
        username: 'Hero',
        seatIndex: 0,
        colorValue: 0xFFD4A44C,
        ratingBefore: 1200,
        ratingAfter: 1200 + delta,
        ratingDelta: delta,
        result: result,
      ),
      OnlineHistoryPlayer(
        userId: 'u2',
        username: opponent,
        seatIndex: 1,
        colorValue: 0xFFF5F0E8,
        ratingBefore: 1200,
        ratingAfter: 1200 - delta,
        ratingDelta: -delta,
        result: result == 'win' ? 'loss' : 'win',
      ),
    ],
  );
}

void main() {
  testWidgets('shows empty state when no online matches exist', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onlineHistoryProvider.overrideWith(
            () => _FakeOnlineHistoryNotifier(
              const OnlineHistoryListState(),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: OnlineHistoryList(currentUserId: 'u1')),
        ),
      ),
    );

    expect(find.text('NO ONLINE MATCHES YET'), findsOneWidget);
  });

  testWidgets('renders ranked & casual cards and triggers Load more', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late _FakeOnlineHistoryNotifier fakeNotifier;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onlineHistoryProvider.overrideWith(() {
            fakeNotifier = _FakeOnlineHistoryNotifier(
              OnlineHistoryListState(
                matches: [
                  _match(id: '1', mode: 'ranked', result: 'win', delta: 16),
                  _match(
                    id: '2',
                    mode: 'casual',
                    result: 'loss',
                    delta: 0,
                    opponent: 'CasualPal',
                  ),
                ],
                hasMore: true,
              ),
            );
            return fakeNotifier;
          }),
        ],
        child: const MaterialApp(
          home: Scaffold(body: OnlineHistoryList(currentUserId: 'u1')),
        ),
      ),
    );

    expect(find.text('RANKED'), findsOneWidget);
    expect(find.text('CASUAL'), findsOneWidget);
    expect(find.text('+16 BP'), findsOneWidget);
    expect(find.text('UNRATED'), findsOneWidget);
    expect(find.text('LOAD MORE'), findsOneWidget);

    await tester.tap(find.text('LOAD MORE'));
    await tester.pump();

    expect(fakeNotifier.loadMoreCalls, 1);
  });

  testWidgets('renders 3-player custom room card cleanly on 320px', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final roomMatch = OnlineHistoryMatch(
      id: 'room-1',
      mode: 'casual',
      roomCode: '48291',
      rows: 9,
      cols: 6,
      turnSeconds: 30,
      status: 'finished',
      winnerId: 'u1',
      endReason: 'timeout',
      turnCount: 6,
      startedAt: DateTime.utc(2026, 12, 27, 10, 0),
      endedAt: DateTime.utc(2026, 12, 27, 10, 3),
      players: const [
        OnlineHistoryPlayer(
          userId: 'u1',
          username: 'Hero',
          seatIndex: 0,
          colorValue: 0xFFD4A44C,
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
          result: 'win',
        ),
        OnlineHistoryPlayer(
          userId: 'u2',
          username: 'Beta',
          seatIndex: 1,
          colorValue: 0xFFF5F0E8,
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
          result: 'loss',
        ),
        OnlineHistoryPlayer(
          userId: 'u3',
          username: 'Gamma',
          seatIndex: 2,
          colorValue: 0xFF14B8A6,
          ratingBefore: 1200,
          ratingAfter: 1200,
          ratingDelta: 0,
          result: 'loss',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onlineHistoryProvider.overrideWith(
            () => _FakeOnlineHistoryNotifier(
              OnlineHistoryListState(matches: [roomMatch]),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: OnlineHistoryList(currentUserId: 'u1')),
        ),
      ),
    );

    expect(find.text('Room 48291 · 3P'), findsOneWidget);
    expect(find.text('ROOM'), findsOneWidget);
    expect(find.text('UNRATED'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
