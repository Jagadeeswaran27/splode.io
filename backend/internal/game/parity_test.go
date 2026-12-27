package game_test

import (
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/game"
)

type parityFile struct {
	Scenarios []parityScenario `json:"scenarios"`
}

type parityScenario struct {
	Name               string         `json:"name"`
	Rows               int            `json:"rows"`
	Cols               int            `json:"cols"`
	Players            []string       `json:"players"`
	InitialTurnCount   int            `json:"initial_turn_count"`
	InitialPlayerIndex int            `json:"initial_player_index"`
	InitialCells       []parityCell   `json:"initial_cells"`
	Moves              []parityMove   `json:"moves"`
	ExpectedFrameCount int            `json:"expected_frame_count"`
	ExpectedFinal      parityExpected `json:"expected_final"`
}

type parityCell struct {
	Row      int    `json:"row"`
	Col      int    `json:"col"`
	OwnerID  string `json:"owner_id"`
	OrbCount int    `json:"orb_count"`
}

type parityMove struct {
	PlayerID string `json:"player_id"`
	Row      int    `json:"row"`
	Col      int    `json:"col"`
}

type parityExpected struct {
	CurrentPlayerIndex int          `json:"current_player_index"`
	TurnCount          int          `json:"turn_count"`
	IsGameOver         bool         `json:"is_game_over"`
	Winner             *string      `json:"winner"`
	CausedExplosion    bool         `json:"caused_explosion"`
	EliminatedPlayers  []string     `json:"eliminated_players"`
	Cells              []parityCell `json:"cells"`
}

func TestCrossEngineParity(t *testing.T) {
	t.Parallel()

	path := filepath.Join("..", "..", "..", "testdata", "parity_scenarios.json")
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("read parity fixture: %v", err)
	}

	var file parityFile
	if err := json.Unmarshal(raw, &file); err != nil {
		t.Fatalf("unmarshal parity fixture: %v", err)
	}
	if len(file.Scenarios) == 0 {
		t.Fatal("expected at least one parity scenario")
	}

	for _, sc := range file.Scenarios {
		t.Run(sc.Name, func(t *testing.T) {
			t.Parallel()

			state, err := game.NewState(sc.Rows, sc.Cols, sc.Players)
			if err != nil {
				t.Fatalf("NewState: %v", err)
			}
			state.TurnCount = sc.InitialTurnCount
			state.CurrentPlayerIndex = sc.InitialPlayerIndex
			for _, c := range sc.InitialCells {
				state.Board[c.Row][c.Col] = game.Cell{
					OwnerID:  c.OwnerID,
					OrbCount: c.OrbCount,
				}
			}

			var lastSteps []game.State
			for i, m := range sc.Moves {
				steps, err := game.ProcessMove(state, m.Row, m.Col, m.PlayerID)
				if err != nil {
					t.Fatalf("move %d (%s at %d,%d): %v", i, m.PlayerID, m.Row, m.Col, err)
				}
				lastSteps = steps
				state = steps[len(steps)-1]
			}

			if len(lastSteps) != sc.ExpectedFrameCount {
				t.Fatalf("frame count = %d, want %d", len(lastSteps), sc.ExpectedFrameCount)
			}
			exp := sc.ExpectedFinal
			if state.CurrentPlayerIndex != exp.CurrentPlayerIndex {
				t.Fatalf("current_player_index = %d, want %d", state.CurrentPlayerIndex, exp.CurrentPlayerIndex)
			}
			if state.TurnCount != exp.TurnCount {
				t.Fatalf("turn_count = %d, want %d", state.TurnCount, exp.TurnCount)
			}
			if state.IsGameOver != exp.IsGameOver {
				t.Fatalf("is_game_over = %v, want %v", state.IsGameOver, exp.IsGameOver)
			}
			wantWinner := ""
			if exp.Winner != nil {
				wantWinner = *exp.Winner
			}
			if state.Winner != wantWinner {
				t.Fatalf("winner = %q, want %q", state.Winner, wantWinner)
			}
			if state.LastMove == nil || state.LastMove.CausedExplosion != exp.CausedExplosion {
				t.Fatalf("caused_explosion mismatch: got %+v, want %v", state.LastMove, exp.CausedExplosion)
			}
			if len(exp.EliminatedPlayers) > 0 {
				if len(state.EliminatedPlayers) != len(exp.EliminatedPlayers) {
					t.Fatalf("eliminated_players = %v, want %v", state.EliminatedPlayers, exp.EliminatedPlayers)
				}
				for i, id := range exp.EliminatedPlayers {
					if state.EliminatedPlayers[i] != id {
						t.Fatalf("eliminated_players[%d] = %q, want %q", i, state.EliminatedPlayers[i], id)
					}
				}
			}

			wantBoard := make(map[[2]int]parityCell, len(exp.Cells))
			for _, c := range exp.Cells {
				wantBoard[[2]int{c.Row, c.Col}] = c
			}
			for r := range state.Rows {
				for c := range state.Cols {
					got := state.Board[r][c]
					want, ok := wantBoard[[2]int{r, c}]
					if !ok {
						if got.OwnerID != "" || got.OrbCount != 0 {
							t.Fatalf("cell (%d,%d) = %+v, want empty", r, c, got)
						}
						continue
					}
					if got.OwnerID != want.OwnerID || got.OrbCount != want.OrbCount {
						t.Fatalf("cell (%d,%d) = %+v, want %+v", r, c, got, want)
					}
				}
			}
		})
	}
}
