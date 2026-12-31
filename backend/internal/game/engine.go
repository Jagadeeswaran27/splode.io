package game

import (
	"errors"
	"slices"
	"strconv"
	"strings"
)

// Sentinel errors returned when a move violates game rules.
var (
	ErrGameOver         = errors.New("game: match is already over")
	ErrWrongTurn        = errors.New("game: not player's turn")
	ErrOutOfBounds      = errors.New("game: cell coordinates out of bounds")
	ErrCellOccupied     = errors.New("game: cell belongs to another player")
	ErrInvalidConfig    = errors.New("game: invalid board or player configuration")
	ErrPlayerEliminated = errors.New("game: player is eliminated")
)

// Cell represents a single square on the Splode grid.
type Cell struct {
	OwnerID  string `json:"owner_id,omitempty"`
	OrbCount int    `json:"orb_count"`
}

// MoveRecord describes a single validated player placement.
type MoveRecord struct {
	PlayerID        string `json:"player_id"`
	Row             int    `json:"row"`
	Col             int    `json:"col"`
	TurnNumber      int    `json:"turn_number"`
	CausedExplosion bool   `json:"caused_explosion"`
}

// State is an immutable snapshot of a match board and turn progression.
type State struct {
	Board              [][]Cell    `json:"board"`
	Rows               int         `json:"rows"`
	Cols               int         `json:"cols"`
	Players            []string    `json:"players"`
	CurrentPlayerIndex int         `json:"current_player_index"`
	EliminatedPlayers  []string    `json:"eliminated_players,omitempty"`
	IsGameOver         bool        `json:"is_game_over"`
	Winner             string      `json:"winner,omitempty"`
	TurnCount          int         `json:"turn_count"`
	LastMove           *MoveRecord `json:"last_move,omitempty"`
}

// CurrentPlayer returns the player ID whose turn it is.
func (s State) CurrentPlayer() string {
	return s.Players[s.CurrentPlayerIndex]
}

// IsEliminated reports whether playerID has already been eliminated from the match.
func (s State) IsEliminated(playerID string) bool {
	return slices.Contains(s.EliminatedPlayers, playerID)
}

// ActivePlayers returns all player IDs that have not been eliminated.
func (s State) ActivePlayers() []string {
	alive := make([]string, 0, len(s.Players))
	for _, id := range s.Players {
		if !s.IsEliminated(id) {
			alive = append(alive, id)
		}
	}
	return alive
}

// Clone returns a deep copy of the state so callers cannot mutate shared slices.
func (s State) Clone() State {
	board := make([][]Cell, s.Rows)
	for r := range s.Rows {
		board[r] = slices.Clone(s.Board[r])
	}
	var lastMove *MoveRecord
	if s.LastMove != nil {
		cp := *s.LastMove
		lastMove = &cp
	}
	return State{
		Board:              board,
		Rows:               s.Rows,
		Cols:               s.Cols,
		Players:            slices.Clone(s.Players),
		CurrentPlayerIndex: s.CurrentPlayerIndex,
		EliminatedPlayers:  slices.Clone(s.EliminatedPlayers),
		IsGameOver:         s.IsGameOver,
		Winner:             s.Winner,
		TurnCount:          s.TurnCount,
		LastMove:           lastMove,
	}
}

// NewState initializes an empty board for the given dimensions and player order.
func NewState(rows, cols int, players []string) (State, error) {
	if rows < 2 || cols < 2 || len(players) < 2 {
		return State{}, ErrInvalidConfig
	}
	board := make([][]Cell, rows)
	for r := range rows {
		board[r] = make([]Cell, cols)
	}
	return State{
		Board:   board,
		Rows:    rows,
		Cols:    cols,
		Players: slices.Clone(players),
	}, nil
}

// CriticalMass returns the number of orthogonal neighbors for (row, col):
// 2 for corners, 3 for edges, 4 for interior cells.
func CriticalMass(row, col, maxRows, maxCols int) int {
	neighbors := 0
	if row > 0 {
		neighbors++
	}
	if row < maxRows-1 {
		neighbors++
	}
	if col > 0 {
		neighbors++
	}
	if col < maxCols-1 {
		neighbors++
	}
	return neighbors
}

// ValidateMove checks whether playerID may place an orb at (row, col).
func ValidateMove(state State, row, col int, playerID string) error {
	if state.IsGameOver {
		return ErrGameOver
	}
	if state.IsEliminated(playerID) {
		return ErrPlayerEliminated
	}
	if state.CurrentPlayer() != playerID {
		return ErrWrongTurn
	}
	if row < 0 || row >= state.Rows || col < 0 || col >= state.Cols {
		return ErrOutOfBounds
	}
	owner := state.Board[row][col].OwnerID
	if owner != "" && owner != playerID {
		return ErrCellOccupied
	}
	return nil
}

// ProcessMove applies a validated move and returns all discrete cascade frames
// matching the Flutter GameEngine:
//   - frame 0: initial placement
//   - odd frames: unstable cells drained (orbs in flight)
//   - even frames (> 0): orbs landed in adjacent cells and owners cleaned up
//
// The final element is the settled state (either game over or switched turn).
func ProcessMove(initial State, row, col int, playerID string) ([]State, error) {
	if err := ValidateMove(initial, row, col, playerID); err != nil {
		return nil, err
	}

	current := initial.Clone()
	steps := make([]State, 0, 1)

	emit := func() {
		steps = append(steps, current.Clone())
	}

	// 1. Initial placement
	current.Board[row][col].OwnerID = playerID
	current.Board[row][col].OrbCount++
	unstable := unstableCells(current.Board, current.Rows, current.Cols)

	current.TurnCount++
	current.LastMove = &MoveRecord{
		PlayerID:        playerID,
		Row:             row,
		Col:             col,
		TurnNumber:      current.TurnCount,
		CausedExplosion: len(unstable) > 0,
	}
	emit()

	// Chain reaction propagation. After one player dominates the board, continue
	// exploding remaining unstable cells so final blasts finish completely,
	// using board-state cycle detection and a high safety cap to stop infinite
	// oscillations on saturated boards.
	const maxPostWinCascades = 40
	var winner string
	won := false
	postWinWaves := 0
	seenPostWinBoards := make(map[string]struct{})

	for len(unstable) > 0 {
		// Phase 1: explode (remove critical mass from unstable cells)
		for _, pos := range unstable {
			mass := CriticalMass(pos[0], pos[1], current.Rows, current.Cols)
			current.Board[pos[0]][pos[1]].OrbCount -= mass
		}
		emit()

		// Phase 2: distribute one orb to each orthogonal neighbor
		for _, pos := range unstable {
			r, c := pos[0], pos[1]
			if r > 0 {
				addOrb(current.Board, r-1, c, playerID)
			}
			if r < current.Rows-1 {
				addOrb(current.Board, r+1, c, playerID)
			}
			if c > 0 {
				addOrb(current.Board, r, c-1, playerID)
			}
			if c < current.Cols-1 {
				addOrb(current.Board, r, c+1, playerID)
			}
		}

		// Cleanup empty cell owners
		for r := range current.Rows {
			for c := range current.Cols {
				cell := &current.Board[r][c]
				if cell.OrbCount == 0 && cell.OwnerID != "" {
					cell.OwnerID = ""
				} else if cell.OrbCount > 0 && cell.OwnerID == "" {
					cell.OwnerID = playerID
				}
			}
		}
		emit()

		if !won {
			if w, over := checkWinner(current); over {
				won = true
				winner = w
				seenPostWinBoards[boardSignature(current.Board, current.Rows, current.Cols)] = struct{}{}
			}
		} else {
			postWinWaves++
			sig := boardSignature(current.Board, current.Rows, current.Cols)
			if _, seen := seenPostWinBoards[sig]; seen || postWinWaves >= maxPostWinCascades {
				break
			}
			seenPostWinBoards[sig] = struct{}{}
		}

		unstable = unstableCells(current.Board, current.Rows, current.Cols)
	}

	if won {
		markEliminatedByBoard(&current)
		current.IsGameOver = true
		current.Winner = winner
		steps[len(steps)-1] = current.Clone()
	} else {
		markEliminatedByBoard(&current)
		if alive := current.ActivePlayers(); len(alive) == 1 {
			current.IsGameOver = true
			current.Winner = alive[0]
		} else {
			current.CurrentPlayerIndex = nextActivePlayerIndex(current)
		}
		steps[len(steps)-1] = current.Clone()
	}

	return steps, nil
}

// EliminatePlayer removes playerID from the match (e.g., on timeout, disconnect,
// or resignation), clears their orbs from the board, advances the turn if it was
// theirs, and ends the match if only one active player remains.
func EliminatePlayer(initial State, playerID string) (State, error) {
	if initial.IsGameOver {
		return State{}, ErrGameOver
	}
	if !slices.Contains(initial.Players, playerID) {
		return State{}, ErrInvalidConfig
	}

	current := initial.Clone()
	if current.IsEliminated(playerID) {
		return current, nil
	}

	current.EliminatedPlayers = append(current.EliminatedPlayers, playerID)
	for r := range current.Rows {
		for c := range current.Cols {
			if current.Board[r][c].OwnerID == playerID {
				current.Board[r][c] = Cell{}
			}
		}
	}

	alive := current.ActivePlayers()
	if len(alive) == 1 {
		current.IsGameOver = true
		current.Winner = alive[0]
		return current, nil
	}
	if initial.CurrentPlayer() == playerID {
		current.CurrentPlayerIndex = nextActivePlayerIndex(current)
	}
	return current, nil
}

func markEliminatedByBoard(state *State) {
	if state.TurnCount <= len(state.Players) {
		return
	}
	present := make(map[string]struct{}, len(state.Players))
	for r := range state.Rows {
		for c := range state.Cols {
			if owner := state.Board[r][c].OwnerID; owner != "" {
				present[owner] = struct{}{}
			}
		}
	}
	for _, id := range state.Players {
		if state.IsEliminated(id) {
			continue
		}
		if _, ok := present[id]; !ok {
			state.EliminatedPlayers = append(state.EliminatedPlayers, id)
		}
	}
}

func nextActivePlayerIndex(state State) int {
	n := len(state.Players)
	for step := 1; step <= n; step++ {
		idx := (state.CurrentPlayerIndex + step) % n
		if !state.IsEliminated(state.Players[idx]) {
			return idx
		}
	}
	return (state.CurrentPlayerIndex + 1) % n
}

func addOrb(board [][]Cell, row, col int, playerID string) {
	board[row][col].OwnerID = playerID
	board[row][col].OrbCount++
}

func unstableCells(board [][]Cell, rows, cols int) [][2]int {
	unstable := [][2]int{}
	for r := range rows {
		for c := range cols {
			if board[r][c].OrbCount >= CriticalMass(r, c, rows, cols) {
				unstable = append(unstable, [2]int{r, c})
			}
		}
	}
	return unstable
}

func boardSignature(board [][]Cell, rows, cols int) string {
	var b strings.Builder
	for r := range rows {
		for c := range cols {
			cell := board[r][c]
			b.WriteString(cell.OwnerID)
			b.WriteByte(':')
			b.WriteString(strconv.Itoa(cell.OrbCount))
			b.WriteByte(';')
		}
	}
	return b.String()
}

func checkWinner(state State) (string, bool) {
	if state.TurnCount <= len(state.Players) {
		return "", false
	}

	var onlyOwner string
	for r := range state.Rows {
		for c := range state.Cols {
			owner := state.Board[r][c].OwnerID
			if owner == "" || state.IsEliminated(owner) {
				continue
			}
			if onlyOwner == "" {
				onlyOwner = owner
			} else if onlyOwner != owner {
				return "", false
			}
		}
	}
	if onlyOwner == "" {
		return "", false
	}
	return onlyOwner, true
}
