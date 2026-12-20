package matchmaker_test

import (
	"errors"
	"math"
	"testing"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
)

func TestSearchWindow(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name string
		wait time.Duration
		want int
	}{
		{name: "0s", wait: 0, want: 100},
		{name: "6s", wait: 6 * time.Second, want: 200},
		{name: "12s", wait: 12 * time.Second, want: 350},
		{name: "25s", wait: 25 * time.Second, want: 500},
		{name: "31s uncapped", wait: 31 * time.Second, want: math.MaxInt},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			if got := matchmaker.SearchWindow(tt.wait); got != tt.want {
				t.Fatalf("SearchWindow(%s) = %d, want %d", tt.wait, got, tt.want)
			}
		})
	}
}

func TestMatchmaker(t *testing.T) {
	t.Parallel()

	pool9x6 := matchmaker.PoolKey{Mode: "ranked", Rows: 9, Cols: 6, TurnSeconds: 30}
	pool6x4 := matchmaker.PoolKey{Mode: "ranked", Rows: 6, Cols: 4, TurnSeconds: 15}

	t.Run("pairs nearby ratings immediately", func(t *testing.T) {
		t.Parallel()
		now := time.Now()
		mm := matchmaker.NewWithClock(func() time.Time { return now })

		if err := mm.Enqueue("u1", 1200, pool9x6); err != nil {
			t.Fatalf("enqueue u1: %v", err)
		}
		if err := mm.Enqueue("u2", 1260, pool9x6); err != nil {
			t.Fatalf("enqueue u2: %v", err)
		}

		matches := mm.MatchOnce()
		if len(matches) != 1 {
			t.Fatalf("expected 1 match, got %d", len(matches))
		}
		if mm.QueueSize() != 0 {
			t.Fatalf("expected empty queue, got %d", mm.QueueSize())
		}
	})

	t.Run("rejects duplicate enqueue", func(t *testing.T) {
		t.Parallel()
		mm := matchmaker.New()
		if err := mm.Enqueue("u1", 1200, pool9x6); err != nil {
			t.Fatalf("enqueue u1: %v", err)
		}
		if err := mm.Enqueue("u1", 1200, pool6x4); !errors.Is(err, matchmaker.ErrAlreadyQueued) {
			t.Fatalf("expected ErrAlreadyQueued, got %v", err)
		}
	})

	t.Run("does not pair across different pools", func(t *testing.T) {
		t.Parallel()
		mm := matchmaker.New()
		_ = mm.Enqueue("u1", 1200, pool9x6)
		_ = mm.Enqueue("u2", 1200, pool6x4)

		if matches := mm.MatchOnce(); len(matches) != 0 {
			t.Fatalf("expected 0 matches across pools, got %d", len(matches))
		}
	})

	t.Run("expands window over wait time", func(t *testing.T) {
		t.Parallel()
		now := time.Date(2026, 12, 20, 10, 0, 0, 0, time.UTC)
		mm := matchmaker.NewWithClock(func() time.Time { return now })

		_ = mm.Enqueue("u1", 1000, pool9x6)
		_ = mm.Enqueue("u2", 1280, pool9x6)

		// At t=0, diff 280 > window 100
		if matches := mm.MatchOnce(); len(matches) != 0 {
			t.Fatalf("expected 0 matches at t=0, got %d", len(matches))
		}

		// At t=12s, window expands to 350 >= 280
		now = now.Add(12 * time.Second)
		matches := mm.MatchOnce()
		if len(matches) != 1 {
			t.Fatalf("expected 1 match at t=12s, got %d", len(matches))
		}
	})

	t.Run("cancel removes waiting player", func(t *testing.T) {
		t.Parallel()
		mm := matchmaker.New()
		_ = mm.Enqueue("u1", 1200, pool9x6)

		if !mm.Cancel("u1") {
			t.Fatal("expected cancel to return true")
		}
		if mm.Cancel("u1") {
			t.Fatal("expected second cancel to return false")
		}
		if mm.QueueSize() != 0 {
			t.Fatalf("expected empty queue, got %d", mm.QueueSize())
		}
	})
}
