import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/game_state.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/core/providers/audio_provider.dart';
import 'package:client/presentation/online/models/online_match_models.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/online/screens/online_match_screen.dart';
import 'package:client/presentation/online/widgets/online_match_over_overlay.dart';
import 'package:client/presentation/social/providers/social_provider.dart';

class _FakeAudioController extends Fake implements AudioController {
  int stopMusicCalls = 0;
  int playMenuMusicCalls = 0;

  @override
  Future<void> stopMusic() async {
    stopMusicCalls++;
  }

  @override
  Future<void> playMenuMusic() async {
    playMenuMusicCalls++;
  }
}

class _FakeOnlineMatchNotifier extends OnlineMatchNotifier {
  final OnlineMatchState _initialState;

  _FakeOnlineMatchNotifier(this._initialState);

  @override
  OnlineMatchState build() => _initialState;
}

class _StubSocialNotifier extends SocialNotifier {
  @override
  SocialState build() => const SocialState(snapshot: SocialSnapshot());
}

OnlineMatchState _buildActiveMatchState({String? roomCode}) {
  final players = roomCode != null
      ? const [
          OnlinePlayer(
            userId: 'u-1',
            username: 'Hero',
            seatIndex: 0,
            color: Color(0xFFD4A44C),
            rating: 1200,
          ),
          OnlinePlayer(
            userId: 'u-2',
            username: 'Beta',
            seatIndex: 1,
            color: Color(0xFFF5F0E8),
            rating: 1200,
          ),
          OnlinePlayer(
            userId: 'u-3',
            username: 'Gamma',
            seatIndex: 2,
            color: Color(0xFF14B8A6),
            rating: 1200,
          ),
        ]
      : const [
          OnlinePlayer(
            userId: 'u-1',
            username: 'Hero',
            seatIndex: 0,
            color: Color(0xFFD4A44C),
            rating: 1200,
          ),
          OnlinePlayer(
            userId: 'u-2',
            username: 'Maya',
            seatIndex: 1,
            color: Color(0xFFF5F0E8),
            rating: 1240,
          ),
        ];

  final state = GameState(
    board: List.generate(9, (_) => List.generate(6, (_) => const Cell())),
    rows: 9,
    cols: 6,
    players: players.map((p) => p.userId).toList(),
    currentPlayerIndex: 0,
    isGameOver: false,
    turnCount: 0,
  );

  final snapshot = OnlineMatchSnapshot(
    matchId: roomCode != null ? 'room-m1' : 'friendly-m1',
    mode: 'casual',
    roomCode: roomCode,
    turnSeconds: 30,
    turnDeadlineMs: DateTime.now().millisecondsSinceEpoch + 30000,
    players: players,
    state: state,
  );

  return OnlineMatchState(
    phase: OnlineMatchPhase.playing,
    myUserId: 'u-1',
    snapshot: snapshot,
    displayState: state,
    history: [state],
  );
}

GoRouter _buildRouter() => GoRouter(
  initialLocation: '/hub',
  routes: [
    GoRoute(
      path: '/hub',
      builder: (context, state) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => context.push('/online/match'),
            child: const Text('OPEN MATCH'),
          ),
        ),
      ),
    ),
    GoRoute(
      path: '/online/match',
      builder: (context, state) => const OnlineMatchScreen(),
    ),
  ],
);

void main() {
  group('OnlineMatchScreen audio lifecycle', () {
    testWidgets(
      'stops menu theme on mount and restarts it on exit for friendly battle',
      (tester) async {
        final fakeAudio = _FakeAudioController();
        final router = _buildRouter();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioProvider.overrideWithValue(fakeAudio),
              onlineMatchProvider.overrideWith(
                () => _FakeOnlineMatchNotifier(_buildActiveMatchState()),
              ),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pump();

        expect(fakeAudio.stopMusicCalls, 0);
        expect(fakeAudio.playMenuMusicCalls, 0);

        await tester.tap(find.text('OPEN MATCH'));
        await tester.pump();
        await tester.pump();

        expect(find.text('CASUAL MATCH'), findsOneWidget);
        expect(fakeAudio.stopMusicCalls, 1);
        expect(fakeAudio.playMenuMusicCalls, 0);

        router.pop();
        await tester.pump();
        await tester.pump();

        expect(find.text('OPEN MATCH'), findsOneWidget);
        expect(fakeAudio.stopMusicCalls, 1);
        expect(fakeAudio.playMenuMusicCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'stops menu theme on mount and restarts it on exit for room matches',
      (tester) async {
        final fakeAudio = _FakeAudioController();
        final router = _buildRouter();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              audioProvider.overrideWithValue(fakeAudio),
              onlineMatchProvider.overrideWith(
                () => _FakeOnlineMatchNotifier(
                  _buildActiveMatchState(roomCode: '48291'),
                ),
              ),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('OPEN MATCH'));
        await tester.pump();
        await tester.pump();

        expect(find.text('ROOM • 48291'), findsOneWidget);
        expect(fakeAudio.stopMusicCalls, 1);
        expect(fakeAudio.playMenuMusicCalls, 0);

        router.pop();
        await tester.pump();
        await tester.pump();

        expect(find.text('OPEN MATCH'), findsOneWidget);
        expect(fakeAudio.stopMusicCalls, 1);
        expect(fakeAudio.playMenuMusicCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets('OnlineMatchOverOverlay covers full screen including AppBar', (
    tester,
  ) async {
    final fakeAudio = _FakeAudioController();
    final base = _buildActiveMatchState(roomCode: '48291');
    final finished = base.copyWith(
      phase: OnlineMatchPhase.finished,
      result: () => const OnlineMatchResult(
        matchId: 'room-m1',
        mode: 'casual',
        winnerId: 'u-1',
        endReason: 'elimination',
        turnCount: 10,
        players: [
          OnlinePlayerResult(
            userId: 'u-1',
            result: 'win',
            ratingBefore: 1200,
            ratingAfter: 1200,
            ratingDelta: 0,
          ),
          OnlinePlayerResult(
            userId: 'u-2',
            result: 'loss',
            ratingBefore: 1200,
            ratingAfter: 1200,
            ratingDelta: 0,
          ),
          OnlinePlayerResult(
            userId: 'u-3',
            result: 'loss',
            ratingBefore: 1200,
            ratingAfter: 1200,
            ratingDelta: 0,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioProvider.overrideWithValue(fakeAudio),
          currentUserProvider.overrideWithValue(null),
          socialProvider.overrideWith(_StubSocialNotifier.new),
          onlineMatchProvider.overrideWith(
            () => _FakeOnlineMatchNotifier(finished),
          ),
        ],
        child: MaterialApp(home: const OnlineMatchScreen()),
      ),
    );
    await tester.pump();

    final screenRect = tester.getRect(find.byType(OnlineMatchScreen));
    final overlayRect = tester.getRect(find.byType(OnlineMatchOverOverlay));
    expect(overlayRect, screenRect);
    expect(overlayRect.top, 0);
    expect(tester.takeException(), isNull);
  });
}
