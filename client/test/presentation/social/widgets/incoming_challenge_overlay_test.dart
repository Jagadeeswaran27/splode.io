import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:client/data/services/online_ws_service.dart';
import 'package:client/data/services/social_service.dart';
import 'package:client/domain/models/social_models.dart';
import 'package:client/presentation/auth/providers/auth_provider.dart';
import 'package:client/presentation/online/providers/online_match_provider.dart';
import 'package:client/presentation/social/providers/social_provider.dart';
import 'package:client/presentation/social/widgets/incoming_challenge_overlay.dart';

class _FakeWsService extends OnlineWsService {
  final _controller = StreamController<OnlineWsEvent>.broadcast();

  @override
  bool get isConnected => true;

  @override
  Stream<OnlineWsEvent> get events => _controller.stream;

  @override
  void send(String type, [Map<String, dynamic>? payload]) {}

  void emit(String type, Map<String, dynamic> payload) {
    _controller.add(OnlineWsEvent(type: type, payload: payload));
  }

  @override
  Future<void> dispose() async => _controller.close();
}

class _NoopSocialService extends SocialService {
  _NoopSocialService()
    : super(clientProvider: () => throw UnimplementedError());

  @override
  Future<SocialSnapshot> fetchSnapshot() async => const SocialSnapshot();

  @override
  void Function()? subscribeToFriendships({
    required String userId,
    required void Function() onChange,
    required void Function(String? deletedFriendshipId) onDelete,
  }) => null;
}

User _makeUser(String id) => User(
  id: id,
  appMetadata: const {},
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-12-27T00:00:00.000Z',
);

void main() {
  testWidgets(
    'renders incoming challenge banner inside MaterialApp.builder (above Overlay) without error',
    (tester) async {
      final ws = _FakeWsService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWithValue(_makeUser('u-1')),
            onlineWsServiceProvider.overrideWith((ref) {
              ref.onDispose(ws.dispose);
              return ws;
            }),
            socialServiceProvider.overrideWithValue(_NoopSocialService()),
          ],
          child: MaterialApp(
            home: const Scaffold(body: SizedBox.shrink()),
            builder: (_, child) => Stack(
              children: [
                child ?? const SizedBox.shrink(),
                const IncomingChallengeOverlay(),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      ws.emit('challenge.incoming', {
        'challenge_id': 'c-42',
        'from_user_id': 'u-2',
        'from_username': 'Maya',
        'from_rating': 1300,
        'rows': 6,
        'cols': 4,
        'turn_seconds': 15,
        'expires_at_ms': DateTime.now().millisecondsSinceEpoch + 45000,
      });
      await tester.pump(Duration.zero);
      await tester.pump();

      expect(find.text('Maya challenged you'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
