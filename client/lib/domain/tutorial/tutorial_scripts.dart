import 'package:client/domain/models/tutorial_step.dart';

/// Returns the ordered curriculum steps for the given Academy [moduleId].
List<TutorialStep> getStepsForModule(String moduleId) {
  if (moduleId == 'edges_and_corners') {
    return const [
      // Phase 1: The Corner Fortress (Steps 0-2)
      TutorialStep(
        headline: 'Strike first from the corner!',
        message:
            'Corners explode at only 2 orbs. Detonate before their adjacent edge reaches critical mass.',
        targetRow: 0,
        targetCol: 0,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Fortify your left flank.',
        message:
            'Your counter-blast re-armed the corner and captured the edge. Now fortify the side edge.',
        targetRow: 1,
        targetCol: 0,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Detonate into the center!',
        message:
            'Center cells take 4 orbs to burst—far too slow against your primed perimeter flank.',
        targetRow: 1,
        targetCol: 0,
        expectedPlayer: 'p1',
      ),
      // Phase 2: The Perimeter Highway (Steps 3-5)
      TutorialStep(
        headline: 'Prime the Perimeter Highway.',
        message:
            'Never attack center defenses head-on. Edges burst at 3 orbs. Prime the top route.',
        targetRow: 0,
        targetCol: 1,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Extend the highway.',
        message:
            'Prime the next edge along the perimeter to connect your route straight to their corner.',
        targetRow: 0,
        targetCol: 4,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Unleash the perimeter wave!',
        message:
            'Detonate your corner to trigger a massive cascade and sweep their defenses from behind.',
        targetRow: 0,
        targetCol: 0,
        expectedPlayer: 'p1',
      ),
    ];
  }

  if (moduleId == 'chain_reactions') {
    return const [
      TutorialStep(
        headline: 'Build your launchpad.',
        message:
            'Chain reactions win matches. Add an orb to prepare an attack on the enemy ahead.',
        targetRow: 7,
        targetCol: 1,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Trigger the first blast.',
        message:
            'Explode your cell to convert the enemy orb and open your path forward.',
        targetRow: 7,
        targetCol: 1,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Advance up the board.',
        message:
            'Detonate your newly captured cell to push deeper into their territory.',
        targetRow: 6,
        targetCol: 1,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Trigger critical mass!',
        message:
            'The enemy has an unstable cluster above. Ignite it with one final explosion.',
        targetRow: 5,
        targetCol: 1,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'The Whirlpool: Build fuse.',
        message:
            'Add an orb to the bottom-left cell to start building an inward spiral.',
        targetRow: 8,
        targetCol: 2,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Arm the adjacent cell.',
        message:
            'Capture the neighboring cell to complete the domino fuse.',
        targetRow: 8,
        targetCol: 2,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Detonate the Whirlpool!',
        message:
            'Watch the chain reaction coil inward and detonate all the way to the center.',
        targetRow: 8,
        targetCol: 1,
        expectedPlayer: 'p1',
      ),
    ];
  }

  if (moduleId == 'capturing') {
    return const [
      TutorialStep(
        headline: 'Prepare your attack.',
        message:
            "You're outnumbered! Place an orb in your base to build toward critical mass.",
        targetRow: 4,
        targetCol: 1,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Capture adjacent orb.',
        message:
            'Critical mass reached! Tap to explode and convert the enemy orb to your team.',
        targetRow: 4,
        targetCol: 1,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Reinforce captured cell.',
        message:
            'Great capture! Build up your new cell to continue driving forward.',
        targetRow: 4,
        targetCol: 2,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Push through defense.',
        message:
            'They are fortifying nearby. Detonate your cell to break through their line.',
        targetRow: 4,
        targetCol: 2,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Ignite frontline cell.',
        message:
            'Your new cell is at critical mass. One tap will trigger the next explosion.',
        targetRow: 4,
        targetCol: 3,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Fortify the frontline.',
        message:
            'Enemy defenses are heavy ahead. Place an orb to arm your forward post.',
        targetRow: 4,
        targetCol: 4,
        expectedPlayer: 'p1',
      ),
      TutorialStep(
        headline: 'Trigger final wipeout!',
        message:
            'One more tap will ignite a massive wave and clear the board.',
        targetRow: 4,
        targetCol: 4,
        expectedPlayer: 'p1',
      ),
    ];
  }

  // Default to basics
  return const [
    TutorialStep(
      headline: 'Tap the center cell.',
      message:
          'Welcome to Splode! Learn critical mass by tapping the highlighted center cell.',
      targetRow: 4,
      targetCol: 2,
      expectedPlayer: 'p1',
    ),
    TutorialStep(
      headline: 'Build to 4 orbs.',
      message:
          'Center cells have 4 neighbors, so they require 4 orbs to explode. Tap again.',
      targetRow: 4,
      targetCol: 2,
      expectedPlayer: 'p1',
    ),
    TutorialStep(
      headline: 'Watch the orb charge.',
      message:
          'Notice how the orb vibrates and grows as it gets closer to bursting.',
      targetRow: 4,
      targetCol: 2,
      expectedPlayer: 'p1',
    ),
    TutorialStep(
      headline: 'Trigger the explosion!',
      message:
          'One more orb causes an explosion that bursts into all 4 adjacent cells.',
      targetRow: 4,
      targetCol: 2,
      expectedPlayer: 'p1',
    ),
    TutorialStep(
      headline: 'Corners need only 2 orbs.',
      message:
          'Corners have only 2 neighbors, making them the fastest detonators. Tap the corner.',
      targetRow: 0,
      targetCol: 0,
      expectedPlayer: 'p1',
    ),
    TutorialStep(
      headline: 'Explode the corner!',
      message:
          'Tap once more to trigger an instant 2-way explosion along the outer borders.',
      targetRow: 0,
      targetCol: 0,
      expectedPlayer: 'p1',
    ),
    TutorialStep(
      headline: 'Edges need 3 orbs.',
      message:
          'Edges have 3 neighbors. Tap the highlighted edge to start building it up.',
      targetRow: 0,
      targetCol: 3,
      expectedPlayer: 'p1',
    ),
    TutorialStep(
      headline: 'Charge the edge.',
      message:
          'Add another orb to bring this edge cell to critical mass.',
      targetRow: 0,
      targetCol: 3,
      expectedPlayer: 'p1',
    ),
    TutorialStep(
      headline: 'Detonate the 3-way burst!',
      message:
          'One more orb triggers a 3-directional shockwave into surrounding cells.',
      targetRow: 0,
      targetCol: 3,
      expectedPlayer: 'p1',
    ),
  ];
}
