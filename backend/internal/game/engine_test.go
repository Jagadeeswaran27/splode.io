package game_test

import (
	"errors"
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/game"
)

func TestNewState(t *testing.T) {
	t.Parallel()

	t.Run("creates empty board", func(t *testing.T) {
		t.Parallel()
		state, err := game.NewState(9, 6, []string{"p1", "p2"})
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if state.Rows != 9 || state.Cols != 6 {
			t.Fatalf("unexpected dimensions: %dx%d", state.Rows, state.Cols)
		}
		if state.CurrentPlayer() != "p1" {
			t.Fatalf("expected p1 first, got %q", state.CurrentPlayer())
		}
		if state.Board[0][0] != (game.Cell{}) {
			t.Fatalf("expected empty corner cell, got %+v", state.Board[0][0])
		}
	})

	t.Run("rejects invalid config", func(t *testing.T) {
		t.Parallel()
		if _, err := game.NewState(1, 6, []string{"p1", "p2"}); !errors.Is(err, game.ErrInvalidConfig) {
			t.Fatalf("expected ErrInvalidConfig, got %v", err)
		}
		if _, err := game.NewState(6, 4, []string{"p1"}); !errors.Is(err, game.ErrInvalidConfig) {
			t.Fatalf("expected ErrInvalidConfig, got %v", err)
		}
	})
}

func TestCriticalMass(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name string
		row  int
		col  int
		want int
	}{
		{name: "top-left corner", row: 0, col: 0, want: 2},
		{name: "bottom-right corner", row: 8, col: 5, want: 2},
		{name: "top edge", row: 0, col: 3, want: 3},
		{name: "left edge", row: 4, col: 0, want: 3},
		{name: "interior", row: 4, col: 3, want: 4},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			if got := game.CriticalMass(tt.row, tt.col, 9, 6); got != tt.want {
				t.Fatalf("CriticalMass(%d, %d) = %d, want %d", tt.row, tt.col, got, tt.want)
			}
		})
	}
}

func TestProcessMove(t *testing.T) {
	t.Parallel()

	t.Run("places orb and switches turn", func(t *testing.T) {
		t.Parallel()
		state, _ := game.NewState(9, 6, []string{"p1", "p2"})

		steps, err := game.ProcessMove(state, 0, 0, "p1")
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if len(steps) != 1 {
			t.Fatalf("expected 1 step, got %d", len(steps))
		}
		final := steps[0]
		if final.Board[0][0].OrbCount != 1 || final.Board[0][0].OwnerID != "p1" {
			t.Fatalf("unexpected cell state: %+v", final.Board[0][0])
		}
		if final.CurrentPlayer() != "p2" || final.TurnCount != 1 {
			t.Fatalf("unexpected turn state: player=%s turn=%d", final.CurrentPlayer(), final.TurnCount)
		}
	})

	t.Run("rejects wrong turn and occupied cell", func(t *testing.T) {
		t.Parallel()
		state, _ := game.NewState(9, 6, []string{"p1", "p2"})
		if _, err := game.ProcessMove(state, 0, 0, "p2"); !errors.Is(err, game.ErrWrongTurn) {
			t.Fatalf("expected ErrWrongTurn, got %v", err)
		}
		steps, _ := game.ProcessMove(state, 0, 0, "p1")
		if _, err := game.ProcessMove(steps[len(steps)-1], 0, 0, "p2"); !errors.Is(err, game.ErrCellOccupied) {
			t.Fatalf("expected ErrCellOccupied, got %v", err)
		}
		if _, err := game.ProcessMove(steps[len(steps)-1], -1, 0, "p2"); !errors.Is(err, game.ErrOutOfBounds) {
			t.Fatalf("expected ErrOutOfBounds, got %v", err)
		}
	})

	t.Run("handles corner explosion and emits 3 frames", func(t *testing.T) {
		t.Parallel()
		state, _ := game.NewState(9, 6, []string{"p1", "p2"})
		state = mustMove(t, state, 0, 0, "p1")
		state = mustMove(t, state, 8, 5, "p2")

		steps, err := game.ProcessMove(state, 0, 0, "p1")
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if len(steps) != 3 {
			t.Fatalf("expected 3 frames, got %d", len(steps))
		}
		final := steps[len(steps)-1]
		if final.Board[0][0] != (game.Cell{}) {
			t.Fatalf("expected exploded corner cleared, got %+v", final.Board[0][0])
		}
		if final.Board[0][1] != (game.Cell{OwnerID: "p1", OrbCount: 1}) {
			t.Fatalf("expected (0,1) captured, got %+v", final.Board[0][1])
		}
		if final.Board[1][0] != (game.Cell{OwnerID: "p1", OrbCount: 1}) {
			t.Fatalf("expected (1,0) captured, got %+v", final.Board[1][0])
		}
		if !final.LastMove.CausedExplosion {
			t.Fatal("expected LastMove.CausedExplosion to be true")
		}
	})

	t.Run("detects win condition matching Dart engine", func(t *testing.T) {
		t.Parallel()
		state, _ := game.NewState(2, 2, []string{"p1", "p2"})
		state = mustMove(t, state, 0, 0, "p1")
		state = mustMove(t, state, 1, 1, "p2")
		state = mustMove(t, state, 0, 1, "p1")
		state = mustMove(t, state, 1, 1, "p2")

		if !state.IsGameOver || state.Winner != "p2" {
			t.Fatalf("expected p2 victory, got over=%v winner=%q", state.IsGameOver, state.Winner)
		}
		if _, err := game.ProcessMove(state, 0, 0, "p1"); !errors.Is(err, game.ErrGameOver) {
			t.Fatalf("expected ErrGameOver, got %v", err)
		}
	})
}

func mustMove(t *testing.T, state game.State, row, col int, playerID string) game.State {
	t.Helper()
	steps, err := game.ProcessMove(state, row, col, playerID)
	if err != nil {
		t.Fatalf("move (%d,%d) by %s failed: %v", row, col, playerID, err)
	}
	return steps[len(steps)-1]
}
