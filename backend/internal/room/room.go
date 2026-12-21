package room

import (
	"context"
	"errors"
	"slices"
	"sync"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/game"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/rating"
)

// Sentinel errors returned by Room / Manager operations.
var (
	ErrRoomNotFound  = errors.New("room: match not found")
	ErrAlreadyActive = errors.New("room: player already in an active match")
	ErrNotInRoom     = errors.New("room: player is not a participant in this match")
	ErrStaleTurn     = errors.New("room: stale or duplicate turn number")
	ErrMatchFinished = errors.New("room: match is already finished")
)

// DefaultDisconnectGrace is the reconnect window before a dropped player forfeits.
const DefaultDisconnectGrace = 45 * time.Second

// Player describes a seated participant in a match room.
type Player struct {
	UserID    string `json:"user_id"`
	Username  string `json:"username,omitempty"`
	SeatIndex int    `json:"seat_index"`
	Color     string `json:"color"`
	Rating    int    `json:"rating"`
}

// Config configures a new match room.
type Config struct {
	MatchID         string
	Mode            string // "ranked" or "casual"
	Rows            int
	Cols            int
	TurnSeconds     int
	StartDelay      time.Duration
	DisconnectGrace time.Duration
	Players         []Player
}

// PlayedMove records a validated move with its server timestamp for replay storage.
type PlayedMove struct {
	TurnNumber      int       `json:"turn_number"`
	UserID          string    `json:"user_id"`
	Row             int       `json:"row"`
	Col             int       `json:"col"`
	CausedExplosion bool      `json:"caused_explosion"`
	PlayedAt        time.Time `json:"played_at"`
}

// PlayerResult summarizes a player's outcome when a match ends.
type PlayerResult struct {
	UserID       string `json:"user_id"`
	Result       string `json:"result"` // "win", "loss", "draw"
	RatingBefore int    `json:"rating_before"`
	RatingAfter  int    `json:"rating_after"`
	RatingDelta  int    `json:"rating_delta"`
}

// Result is the durable outcome emitted when a match finishes.
type Result struct {
	MatchID    string         `json:"match_id"`
	Mode       string         `json:"mode"`
	WinnerID   string         `json:"winner_id,omitempty"`
	EndReason  string         `json:"end_reason"`
	TurnCount  int            `json:"turn_count"`
	Players    []PlayerResult `json:"players"`
	Moves      []PlayedMove   `json:"moves"`
	StartedAt  time.Time      `json:"started_at"`
	FinishedAt time.Time      `json:"finished_at"`
}

// Snapshot is the authoritative state sent on match start and reconnect.
type Snapshot struct {
	MatchID        string     `json:"match_id"`
	Mode           string     `json:"mode"`
	TurnSeconds    int        `json:"turn_seconds"`
	TurnDeadlineMS int64      `json:"turn_deadline_ms"`
	ServerNowMS    int64      `json:"server_now_ms"`
	Players        []Player   `json:"players"`
	State          game.State `json:"state"`
	EndReason      string     `json:"end_reason,omitempty"`
}

// Recorder persists match completion milestones (e.g., to Supabase).
type Recorder interface {
	RecordMatchResult(ctx context.Context, result Result) error
}

// Room holds the authoritative state of a single active match.
type Room struct {
	mu              sync.Mutex
	cfg             Config
	state           game.State
	moves           []PlayedMove
	disconnectedAt  map[string]time.Time
	startedAt       time.Time
	turnDeadline    time.Time
	finished        bool
	endReason       string
	disconnectGrace time.Duration
	nowFunc         func() time.Time
}

// Manager tracks active rooms by match ID and by participating user ID.
type Manager struct {
	mu       sync.Mutex
	byMatch  map[string]*Room
	byUser   map[string]*Room
	recorder Recorder
	nowFunc  func() time.Time
}

// NewManager creates a Manager using the optional Recorder for match persistence.
func NewManager(recorder Recorder) *Manager {
	return &Manager{
		byMatch:  make(map[string]*Room),
		byUser:   make(map[string]*Room),
		recorder: recorder,
		nowFunc:  time.Now,
	}
}

// Create initializes a new active room and registers all players.
func (m *Manager) Create(cfg Config) (*Room, error) {
	if len(cfg.Players) < 2 {
		return nil, game.ErrInvalidConfig
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	for _, p := range cfg.Players {
		if _, exists := m.byUser[p.UserID]; exists {
			return nil, ErrAlreadyActive
		}
	}

	playerIDs := make([]string, len(cfg.Players))
	for i, p := range cfg.Players {
		playerIDs[i] = p.UserID
	}

	state, err := game.NewState(cfg.Rows, cfg.Cols, playerIDs)
	if err != nil {
		return nil, err
	}

	grace := cfg.DisconnectGrace
	if grace <= 0 {
		grace = DefaultDisconnectGrace
	}
	now := m.nowFunc()
	startDelay := max(cfg.StartDelay, 0)
	r := &Room{
		cfg:             cfg,
		state:           state,
		moves:           []PlayedMove{},
		disconnectedAt:  make(map[string]time.Time),
		startedAt:       now,
		turnDeadline:    now.Add(startDelay + time.Duration(cfg.TurnSeconds)*time.Second),
		disconnectGrace: grace,
		nowFunc:         m.nowFunc,
	}

	m.byMatch[cfg.MatchID] = r
	for _, p := range cfg.Players {
		m.byUser[p.UserID] = r
	}
	return r, nil
}

// Get returns the active room for matchID.
func (m *Manager) Get(matchID string) (*Room, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	r, ok := m.byMatch[matchID]
	return r, ok
}

// GetByUser returns the active room a user is currently participating in.
func (m *Manager) GetByUser(userID string) (*Room, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	r, ok := m.byUser[userID]
	return r, ok
}

// ActiveRooms returns a snapshot slice of all currently tracked active rooms.
func (m *Manager) ActiveRooms() []*Room {
	m.mu.Lock()
	defer m.mu.Unlock()
	list := make([]*Room, 0, len(m.byMatch))
	for _, r := range m.byMatch {
		list = append(list, r)
	}
	return list
}

// MatchID returns the room's immutable match identifier.
func (r *Room) MatchID() string {
	return r.cfg.MatchID
}

// DisconnectGraceSeconds returns the reconnect grace window in whole seconds.
func (r *Room) DisconnectGraceSeconds() int {
	return int(r.disconnectGrace.Seconds())
}

// PlayerIDs returns a copy of all seated player user IDs.
func (r *Room) PlayerIDs() []string {
	ids := make([]string, len(r.cfg.Players))
	for i, p := range r.cfg.Players {
		ids[i] = p.UserID
	}
	return ids
}

// CheckExpired finalizes the room if either a disconnect grace window or the
// active turn clock has expired. Returns (result, true) if finalized by this call.
func (r *Room) CheckExpired() (*Result, bool) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.finished {
		return nil, false
	}

	now := r.nowFunc()
	for userID, droppedAt := range r.disconnectedAt {
		if now.Sub(droppedAt) >= r.disconnectGrace {
			res := r.finalizeLocked(r.opponentOf(userID), "abandon", now)
			return &res, true
		}
	}
	if !now.Before(r.turnDeadline) {
		timedOut := r.state.CurrentPlayer()
		res := r.finalizeLocked(r.opponentOf(timedOut), "timeout", now)
		return &res, true
	}
	return nil, false
}

// Finish removes a completed match from active tracking and persists the result.
func (m *Manager) Finish(ctx context.Context, matchID string, res Result) error {
	m.mu.Lock()
	r, ok := m.byMatch[matchID]
	if ok {
		delete(m.byMatch, matchID)
		for _, p := range r.cfg.Players {
			delete(m.byUser, p.UserID)
		}
	}
	recorder := m.recorder
	m.mu.Unlock()

	if !ok {
		return ErrRoomNotFound
	}
	if recorder != nil {
		return recorder.RecordMatchResult(ctx, res)
	}
	return nil
}

// Snapshot returns a defensive copy of the room's current authoritative state.
func (r *Room) Snapshot() Snapshot {
	r.mu.Lock()
	defer r.mu.Unlock()
	return Snapshot{
		MatchID:        r.cfg.MatchID,
		Mode:           r.cfg.Mode,
		TurnSeconds:    r.cfg.TurnSeconds,
		TurnDeadlineMS: r.turnDeadline.UnixMilli(),
		ServerNowMS:    r.nowFunc().UnixMilli(),
		Players:        slices.Clone(r.cfg.Players),
		State:          r.state.Clone(),
		EndReason:      r.endReason,
	}
}

// ApplyMove validates turn_number idempotency and executes the move via game.ProcessMove.
// If the move ends the match, completed is non-nil.
func (r *Room) ApplyMove(userID string, row, col, expectedTurn int) (steps []game.State, completed *Result, err error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if r.finished {
		return nil, nil, ErrMatchFinished
	}
	if !r.hasPlayer(userID) {
		return nil, nil, ErrNotInRoom
	}
	if expectedTurn != r.state.TurnCount {
		return nil, nil, ErrStaleTurn
	}

	steps, err = game.ProcessMove(r.state, row, col, userID)
	if err != nil {
		return nil, nil, err
	}

	final := steps[len(steps)-1]
	r.state = final
	now := r.nowFunc()
	r.turnDeadline = now.Add(time.Duration(r.cfg.TurnSeconds) * time.Second)
	r.moves = append(r.moves, PlayedMove{
		TurnNumber:      final.TurnCount,
		UserID:          userID,
		Row:             row,
		Col:             col,
		CausedExplosion: final.LastMove != nil && final.LastMove.CausedExplosion,
		PlayedAt:        now,
	})

	if final.IsGameOver {
		res := r.finalizeLocked(final.Winner, "elimination", now)
		return steps, &res, nil
	}
	return steps, nil, nil
}

// Resign forfeits the match on behalf of userID and returns the final result.
func (r *Room) Resign(userID string) (Result, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if r.finished {
		return Result{}, ErrMatchFinished
	}
	if !r.hasPlayer(userID) {
		return Result{}, ErrNotInRoom
	}

	winnerID := r.opponentOf(userID)
	return r.finalizeLocked(winnerID, "resign", r.nowFunc()), nil
}

// MarkDisconnected starts the disconnect grace timer for userID.
func (r *Room) MarkDisconnected(userID string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if !r.hasPlayer(userID) {
		return ErrNotInRoom
	}
	if _, already := r.disconnectedAt[userID]; !already {
		r.disconnectedAt[userID] = r.nowFunc()
	}
	return nil
}

// MarkReconnected clears the disconnect grace timer for userID.
func (r *Room) MarkReconnected(userID string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if !r.hasPlayer(userID) {
		return ErrNotInRoom
	}
	delete(r.disconnectedAt, userID)
	return nil
}

func (r *Room) hasPlayer(userID string) bool {
	for _, p := range r.cfg.Players {
		if p.UserID == userID {
			return true
		}
	}
	return false
}

func (r *Room) opponentOf(userID string) string {
	for _, p := range r.cfg.Players {
		if p.UserID != userID {
			return p.UserID
		}
	}
	return ""
}

func (r *Room) finalizeLocked(winnerID, reason string, finishedAt time.Time) Result {
	r.finished = true
	r.endReason = reason
	r.state.IsGameOver = true
	r.state.Winner = winnerID

	results := make([]PlayerResult, len(r.cfg.Players))
	var deltas rating.Delta
	if r.cfg.Mode == "ranked" && len(r.cfg.Players) == 2 {
		scoreA := 0.5
		if winnerID == r.cfg.Players[0].UserID {
			scoreA = 1.0
		} else if winnerID == r.cfg.Players[1].UserID {
			scoreA = 0.0
		}
		deltas = rating.Calculate(
			r.cfg.Players[0].Rating,
			r.cfg.Players[1].Rating,
			scoreA,
			rating.DefaultKFactor,
		)
	}

	for i, p := range r.cfg.Players {
		resLabel := "draw"
		if winnerID != "" {
			if p.UserID == winnerID {
				resLabel = "win"
			} else {
				resLabel = "loss"
			}
		}

		delta := 0
		if r.cfg.Mode == "ranked" && len(r.cfg.Players) == 2 {
			if i == 0 {
				delta = deltas.PlayerA
			} else {
				delta = deltas.PlayerB
			}
		}

		results[i] = PlayerResult{
			UserID:       p.UserID,
			Result:       resLabel,
			RatingBefore: p.Rating,
			RatingAfter:  p.Rating + delta,
			RatingDelta:  delta,
		}
	}

	return Result{
		MatchID:    r.cfg.MatchID,
		Mode:       r.cfg.Mode,
		WinnerID:   winnerID,
		EndReason:  reason,
		TurnCount:  r.state.TurnCount,
		Players:    results,
		Moves:      slices.Clone(r.moves),
		StartedAt:  r.startedAt,
		FinishedAt: finishedAt,
	}
}
