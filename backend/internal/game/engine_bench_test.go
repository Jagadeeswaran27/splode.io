package game_test

import (
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/game"
)

func BenchmarkProcessMoveSimple(b *testing.B) {
	base, err := game.NewState(9, 6, []string{"p1", "p2"})
	if err != nil {
		b.Fatal(err)
	}
	b.ReportAllocs()

	for b.Loop() {
		if _, err := game.ProcessMove(base, 4, 3, "p1"); err != nil {
			b.Fatal(err)
		}
	}
}

func BenchmarkProcessMoveChainReaction(b *testing.B) {
	base, err := game.NewState(9, 6, []string{"p1", "p2"})
	if err != nil {
		b.Fatal(err)
	}
	// Seed a chain of primed edge/corner cells across the top row.
	for c := range 5 {
		mass := game.CriticalMass(0, c, 9, 6)
		base.Board[0][c] = game.Cell{OwnerID: "p1", OrbCount: mass - 1}
	}
	base.Board[8][5] = game.Cell{OwnerID: "p2", OrbCount: 1}
	base.TurnCount = 10

	b.ReportAllocs()
	for b.Loop() {
		if _, err := game.ProcessMove(base, 0, 0, "p1"); err != nil {
			b.Fatal(err)
		}
	}
}
