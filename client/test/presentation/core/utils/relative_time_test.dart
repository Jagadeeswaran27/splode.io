import 'package:flutter_test/flutter_test.dart';

import 'package:client/presentation/core/utils/relative_time.dart';

void main() {
  test('formatLastSeen formats explicit relative buckets', () {
    final now = DateTime(2026, 12, 30, 14, 0);

    expect(
      formatLastSeen(now.subtract(const Duration(seconds: 20)), now: now),
      'Last seen just now',
    );
    expect(
      formatLastSeen(now.subtract(const Duration(minutes: 5)), now: now),
      'Last seen 5m ago',
    );
    expect(
      formatLastSeen(now.subtract(const Duration(hours: 3)), now: now),
      'Last seen 3h ago',
    );
    expect(
      formatLastSeen(DateTime(2026, 12, 29, 22, 0), now: now),
      'Last seen yesterday',
    );
    expect(
      formatLastSeen(DateTime(2026, 12, 27, 10, 0), now: now),
      'Last seen 3d ago',
    );
    expect(
      formatLastSeen(DateTime(2026, 12, 10, 10, 0), now: now),
      'Last seen Dec 10',
    );
    expect(
      formatLastSeen(DateTime(2025, 11, 4, 10, 0), now: now),
      'Last seen Nov 4, 2025',
    );
  });
}
