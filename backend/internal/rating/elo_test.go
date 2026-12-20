package rating_test

import (
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/rating"
)

func TestCalculate(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name    string
		ratingA int
		ratingB int
		scoreA  float64
		wantA   int
		wantB   int
	}{
		{
			name:    "equal ratings win",
			ratingA: 1200,
			ratingB: 1200,
			scoreA:  1.0,
			wantA:   16,
			wantB:   -16,
		},
		{
			name:    "equal ratings draw",
			ratingA: 1200,
			ratingB: 1200,
			scoreA:  0.5,
			wantA:   0,
			wantB:   0,
		},
		{
			name:    "upset win awards more points",
			ratingA: 1000,
			ratingB: 1400,
			scoreA:  1.0,
			wantA:   29,
			wantB:   -29,
		},
		{
			name:    "clamps rating floor at zero",
			ratingA: 5,
			ratingB: 1200,
			scoreA:  0.0,
			wantA:   0,
			wantB:   0,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			got := rating.Calculate(tt.ratingA, tt.ratingB, tt.scoreA, rating.DefaultKFactor)
			if got.PlayerA != tt.wantA || got.PlayerB != tt.wantB {
				t.Fatalf("got (%d, %d), want (%d, %d)", got.PlayerA, got.PlayerB, tt.wantA, tt.wantB)
			}
		})
	}
}
