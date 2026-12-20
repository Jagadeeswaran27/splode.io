package rating

import "math"

const (
	// DefaultKFactor controls maximum rating swing per ranked match.
	DefaultKFactor = 32.0
	minRating      = 0
	maxRating      = 99999
)

// Delta holds the signed rating changes for both players in a 1v1 match.
type Delta struct {
	PlayerA int
	PlayerB int
}

// Calculate computes Elo-based BP deltas for a 1v1 match.
// scoreA should be 1.0 (player A win), 0.5 (draw), or 0.0 (player A loss).
// Rating updates are clamped so neither player drops below 0 or exceeds 99999.
func Calculate(ratingA, ratingB int, scoreA, kFactor float64) Delta {
	if kFactor <= 0 {
		kFactor = DefaultKFactor
	}

	expectedA := 1.0 / (1.0 + math.Pow(10, float64(ratingB-ratingA)/400.0))
	expectedB := 1.0 - expectedA
	scoreB := 1.0 - scoreA

	deltaA := int(math.Round(kFactor * (scoreA - expectedA)))
	deltaB := int(math.Round(kFactor * (scoreB - expectedB)))

	return Delta{
		PlayerA: clampDelta(ratingA, deltaA),
		PlayerB: clampDelta(ratingB, deltaB),
	}
}

func clampDelta(rating, delta int) int {
	next := rating + delta
	if next < minRating {
		return minRating - rating
	}
	if next > maxRating {
		return maxRating - rating
	}
	return delta
}
