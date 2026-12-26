/// Single source of truth for ranked VS Bot Blast Points (BP) deltas.
///
/// Only `hard` and `expert` ranked bot matches modify BP.
int calculateBotBpDelta({
  required String difficulty,
  required String result,
  required bool isRanked,
}) {
  if (!isRanked) return 0;
  if (difficulty == 'hard') {
    return result == 'win' ? 10 : -5;
  }
  if (difficulty == 'expert') {
    return result == 'win' ? 20 : -5;
  }
  return 0;
}
