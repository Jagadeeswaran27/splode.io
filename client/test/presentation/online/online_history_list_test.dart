import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/archive_filters.dart';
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

  testWidgets('renders ranked & casual cards and auto-loads on scroll', (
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
                  for (int i = 3; i <= 15; i++)
                    _match(
                      id: '$i',
                      mode: 'casual',
                      result: 'win',
                      delta: 0,
                      opponent: 'Peer$i',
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
    expect(find.text('CASUAL'), findsWidgets);
    expect(find.text('+16 BP'), findsOneWidget);
    expect(find.text('UNRATED'), findsWidgets);
    expect(find.text('LOAD MORE'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -1600));
    await tester.pump();

    expect(fakeNotifier.loadMoreCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('shows filtered empty state and clears filters', (tester) async {
    late _FakeOnlineHistoryNotifier fakeNotifier;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onlineHistoryProvider.overrideWith(() {
            fakeNotifier = _FakeOnlineHistoryNotifier(
              const OnlineHistoryListState(
                filter: OnlineHistoryFilter(type: OnlineMatchTypeFilter.room),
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

    expect(find.text('NO MATCHES FOUND'), findsOneWidget);
    expect(find.text('CLEAR FILTERS'), findsOneWidget);

    await tester.tap(find.text('CLEAR FILTERS'));
    await tester.pump();

    expect(fakeNotifier.state.filter.isActive, isFalse);
  });

  testWidgets('opens Online filter sheet and applies date filter', (
    tester,
  ) async {
    late _FakeOnlineHistoryNotifier fakeNotifier;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onlineHistoryProvider.overrideWith(() {
            fakeNotifier = _FakeOnlineHistoryNotifier(
              OnlineHistoryListState(
                matches: [
                  _match(id: '1', mode: 'ranked', result: 'win', delta: 16),
                ],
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

    await tester.tap(find.byTooltip('Filters'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('MATCH TYPE'), findsOneWidget);
    expect(find.text('DATE'), findsOneWidget);

    await tester.tap(find.text('Room'));
    await tester.tap(find.text('Today'));
    await tester.tap(find.text('APPLY FILTERS'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(fakeNotifier.state.filter.type, OnlineMatchTypeFilter.room);
    expect(fakeNotifier.state.filter.datePreset, ArchiveDatePreset.today);
    expect(find.text('Room'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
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
