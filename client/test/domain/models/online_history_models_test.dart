import 'package:flutter_test/flutter_test.dart';

import 'package:client/domain/models/online_history_models.dart';

void main() {
  test('OnlineHistoryMatch renders anonymized opponent as Deleted Player', () {
    final match = OnlineHistoryMatch.fromJson(
      {
        'id': 'm-1',
        'mode': 'ranked',
        'rows': 6,
        'cols': 4,
        'turn_seconds': 30,
        'status': 'finished',
        'winner_id': 'u-1',
        'end_reason': 'elimination',
        'turn_count': 8,
        'started_at': '2026-12-30T10:00:00.000Z',
        'ended_at': '2026-12-30T10:05:00.000Z',
        'match_players': [
          {
            'match_id': 'm-1',
            'user_id': 'u-1',
            'seat_index': 0,
            'color': '#D4A44C',
            'rating_before': 1200,
            'rating_after': 1216,
            'rating_delta': 16,
            'result': 'win',
            'username': 'Hero',
            'avatar_url': null,
          },
          {
            'match_id': 'm-1',
            'user_id': null,
            'seat_index': 1,
            'color': '#F5F0E8',
            'rating_before': 1200,
            'rating_after': 1184,
            'rating_delta': -16,
            'result': 'loss',
            'username': 'Deleted Player',
            'avatar_url': null,
          },
        ],
      },
      profilesById: const {},
      currentUserId: 'u-1',
    );

    final opp = match.opponentOf('u-1');
    expect(opp, isNotNull);
    expect(opp!.isDeleted, isTrue);
    expect(opp.username, 'Deleted Player');
    expect(opp.userId, 'deleted-seat-1');
    expect(opp.avatarUrl, isNull);
  });
}
