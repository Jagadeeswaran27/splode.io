import 'package:flutter_test/flutter_test.dart';

import 'package:client/domain/models/social_models.dart';

void main() {
  group('formatFriendCode', () {
    test('prefixes valid 6-char code with SPL- and uppercases', () {
      expect(formatFriendCode('k7m9p2'), 'SPL-K7M9P2');
      expect(formatFriendCode('  AB23CD  '), 'SPL-AB23CD');
    });

    test('returns trimmed input when length is not 6', () {
      expect(formatFriendCode(''), '');
      expect(formatFriendCode('abc'), 'ABC');
    });
  });

  group('SocialSnapshot.fromJson', () {
    test('parses all lists and resolves relations and friendship IDs', () {
      final snapshot = SocialSnapshot.fromJson({
        'my_friend_code': 'K7M9P2',
        'friends': [
          {
            'friendship_id': 'f-1',
            'user_id': 'u-friend',
            'username': 'Maya',
            'blast_points': 1310,
            'total_wins': 9,
            'total_losses': 4,
            'is_guest': false,
            'since': '2026-12-27T05:00:00Z',
          },
        ],
        'incoming_requests': [
          {
            'friendship_id': 'f-2',
            'user_id': 'u-in',
            'username': 'Guest_12345',
            'blast_points': 1200,
            'is_guest': true,
            'created_at': '2026-12-27T05:10:00Z',
          },
        ],
        'outgoing_requests': [
          {
            'friendship_id': 'f-3',
            'user_id': 'u-out',
            'username': 'Arun',
            'blast_points': 1280,
            'is_guest': false,
            'created_at': '2026-12-27T05:20:00Z',
          },
        ],
        'blocked_users': [
          {
            'user_id': 'u-blk',
            'username': 'Troll',
            'blocked_at': '2026-12-27T05:30:00Z',
          },
        ],
      });

      expect(snapshot.displayFriendCode, 'SPL-K7M9P2');
      expect(snapshot.relationFor('u-friend'), FriendRelation.friends);
      expect(snapshot.relationFor('u-in'), FriendRelation.incomingPending);
      expect(snapshot.relationFor('u-out'), FriendRelation.outgoingPending);
      expect(snapshot.relationFor('u-stranger'), FriendRelation.none);
      expect(snapshot.isBlocked('u-blk'), isTrue);
      expect(snapshot.isBlocked('u-friend'), isFalse);
      expect(snapshot.friendshipIdFor('u-friend'), 'f-1');
      expect(snapshot.friendshipIdFor('u-in'), 'f-2');
      expect(snapshot.friendshipIdFor('u-out'), 'f-3');
      expect(snapshot.friendshipIdFor('u-stranger'), isNull);
    });
  });

  group('FriendRelation.fromApi', () {
    test('maps API strings and defaults unknown values to none', () {
      expect(FriendRelation.fromApi('friends'), FriendRelation.friends);
      expect(
        FriendRelation.fromApi('incoming_pending'),
        FriendRelation.incomingPending,
      );
      expect(
        FriendRelation.fromApi('outgoing_pending'),
        FriendRelation.outgoingPending,
      );
      expect(FriendRelation.fromApi('unknown'), FriendRelation.none);
      expect(FriendRelation.fromApi(null), FriendRelation.none);
    });
  });
}
