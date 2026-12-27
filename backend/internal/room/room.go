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
	ErrRoomNotFound     = errors.New("room: match not found")
	ErrAlreadyActive    = errors.New("room: player already in an active match")
	ErrNotInRoom        = errors.New("room: player is not a participant in this match")
	ErrStaleTurn        = errors.New("room: stale or duplicate turn number")
	ErrMatchFinished    = errors.New("room: match is already finished")
	ErrPlayerEliminated = errors.New("room: player is eliminated")
)

// Default reconnect windows before a dropped player forfeits/is eliminated.
const (
	DefaultDisconnectGrace = 45 * time.Second
	CustomRoomOffTurnGrace = 60 * time.Second
)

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
	RoomCode        string // Non-empty for custom rooms (always unranked)
	HostID          string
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

// EliminationEvent records a non-board elimination (timeout, abandon, resign)
// so archived 3-4 player room replays reconstruct deterministically.
type EliminationEvent struct {
	UserID    string    `json:"user_id"`
	AfterTurn int       `json:"after_turn"`
	Reason    string    `json:"reason"`
	At        time.Time `json:"at"`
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
	MatchID      string             `json:"match_id"`
	Mode         string             `json:"mode"`
	WinnerID     string             `json:"winner_id,omitempty"`
	EndReason    string             `json:"end_reason"`
	TurnCount    int                `json:"turn_count"`
	Players      []PlayerResult     `json:"players"`
	Moves        []PlayedMove       `json:"moves"`
	Eliminations []EliminationEvent `json:"eliminations,omitempty"`
	StartedAt    time.Time          `json:"started_at"`
	FinishedAt   time.Time          `json:"finished_at"`
}

// Snapshot is the authoritative state sent on match start and reconnect.
type Snapshot struct {
	MatchID                 string           `json:"match_id"`
	Mode                    string           `json:"mode"`
	RoomCode                string           `json:"room_code,omitempty"`
	HostID                  string           `json:"host_id,omitempty"`
	TurnSeconds             int              `json:"turn_seconds"`
	TurnDeadlineMS          int64            `json:"turn_deadline_ms"`
	ServerNowMS             int64            `json:"server_now_ms"`
	DisconnectedDeadlinesMS map[string]int64 `json:"disconnected_deadlines_ms,omitempty"`
	Players                 []Player         `json:"players"`
	State                   game.State       `json:"state"`
	EndReason               string           `json:"end_reason,omitempty"`
}

// ExpiryEvent describes either a single-player elimination or a match-ending expiry.
type ExpiryEvent struct {
	EliminatedUserID string
	Reason           string // "timeout" or "abandon"
	Result           *Result
}

// Recorder persists match completion milestones (e.g., to Supabase).
type Recorder interface {
	RecordMatchResult(ctx context.Context, result Result) error
}

// Room holds the authoritative state of a single active match.
type Room struct {
	mu                  sync.Mutex
	cfg                 Config
	state               game.State
	moves               []PlayedMove
	eliminations        []EliminationEvent
	disconnectedAt      map[string]time.Time
	turnDisconnected    map[string]bool
	turnDisconnectReset bool
	startedAt           time.Time
	turnDeadline        time.Time
	finished            bool
	endReason           string
	disconnectGrace     time.Duration
	nowFunc             func() time.Time
}

// Manager tracks active rooms by match ID, room code, active player, and spectator.
type Manager struct {
	mu          sync.Mutex
	byMatch     map[string]*Room
	byCode      map[string]*Room
	byUser      map[string]*Room
	bySpectator map[string]*Room
	recorder    Recorder
	nowFunc     func() time.Time
}

// NewManager creates a Manager using the optional Recorder for match persistence.
func NewManager(recorder Recorder) *Manager {
	return &Manager{
		byMatch:     make(map[string]*Room),
		byCode:      make(map[string]*Room),
		byUser:      make(map[string]*Room),
		bySpectator: make(map[string]*Room),
		recorder:    recorder,
		nowFunc:     time.Now,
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

	// Custom rooms are strictly unranked.
	if cfg.RoomCode != "" {
		cfg.Mode = "casual"
	}

	grace := cfg.DisconnectGrace
	if grace <= 0 {
		if cfg.RoomCode != "" {
			grace = CustomRoomOffTurnGrace
		} else {
			grace = DefaultDisconnectGrace
		}
	}
	now := m.nowFunc()
	startDelay := max(cfg.StartDelay, 0)
	r := &Room{
		cfg:              cfg,
		state:            state,
		moves:            []PlayedMove{},
		disconnectedAt:   make(map[string]time.Time),
		turnDisconnected: make(map[string]bool),
		startedAt:        now,
		turnDeadline:     now.Add(startDelay + time.Duration(cfg.TurnSeconds)*time.Second),
		disconnectGrace:  grace,
		nowFunc:          m.nowFunc,
	}

	m.byMatch[cfg.MatchID] = r
	if cfg.RoomCode != "" {
		m.byCode[cfg.RoomCode] = r
	}
	for _, p := range cfg.Players {
		m.byUser[p.UserID] = r
		delete(m.bySpectator, p.UserID)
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

// GetByUser returns the active match a non-eliminated user is currently playing.
func (m *Manager) GetByUser(userID string) (*Room, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	r, ok := m.byUser[userID]
	return r, ok
}

// GetSpectating returns the active room a user is currently spectating, if any.
func (m *Manager) GetSpectating(userID string) (*Room, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	r, ok := m.bySpectator[userID]
	return r, ok
}

// SyncEliminated releases eliminated players from active-match lock (byUser)
// so they can join another room immediately, while keeping them attached as
// spectators of r until they join another room/queue/match.
func (m *Manager) SyncEliminated(r *Room) []string {
	elimIDs := r.EliminatedIDs()
	if len(elimIDs) == 0 {
		return nil
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	var detached []string
	for _, id := range elimIDs {
		if m.byUser[id] == r {
			delete(m.byUser, id)
			if _, exists := m.byMatch[r.cfg.MatchID]; exists {
				m.bySpectator[id] = r
			}
			detached = append(detached, id)
		}
	}
	return detached
}

// AttachSpectator re-attaches an eliminated participant to an in-progress custom
// room by code, provided they are not actively playing another match.
func (m *Manager) AttachSpectator(roomCode, userID string) (*Room, bool) {
	if roomCode == "" {
		return nil, false
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, playing := m.byUser[userID]; playing {
		return nil, false
	}
	r, ok := m.byCode[roomCode]
	if !ok || !r.HasPlayer(userID) || !r.IsEliminated(userID) {
		return nil, false
	}
	m.bySpectator[userID] = r
	return r, true
}

// DetachSpectator stops routing spectated room broadcasts to userID without
// removing them from any room's durable player list.
func (m *Manager) DetachSpectator(userID string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	delete(m.bySpectator, userID)
}

// AudienceIDs returns active players plus spectators currently watching r.
func (m *Manager) AudienceIDs(r *Room) []string {
	ids := r.PlayerIDs()
	m.mu.Lock()
	defer m.mu.Unlock()
	audience := make([]string, 0, len(ids))
	for _, id := range ids {
		if m.byUser[id] == r || (m.bySpectator[id] == r && m.byUser[id] == nil) {
			audience = append(audience, id)
		}
	}
	return audience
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

// IsCustomRoom reports whether this room follows custom room rules.
func (r *Room) IsCustomRoom() bool {
	return r.cfg.RoomCode != ""
}

// IsEliminated reports whether userID has already been eliminated from this match.
func (r *Room) IsEliminated(userID string) bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.state.IsEliminated(userID)
}

// HasPlayer reports whether userID is a seated participant in this room.
func (r *Room) HasPlayer(userID string) bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.hasPlayer(userID)
}

// EliminatedIDs returns a defensive copy of all eliminated player IDs.
func (r *Room) EliminatedIDs() []string {
	r.mu.Lock()
	defer r.mu.Unlock()
	return slices.Clone(r.state.EliminatedPlayers)
}

// DisconnectDeadlineMS returns the active reconnect deadline in Unix milliseconds
// for a disconnected player (turn deadline if on-turn in a custom room, else grace deadline).
func (r *Room) DisconnectDeadlineMS(userID string) int64 {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.turnDisconnected[userID] {
		return r.turnDeadline.UnixMilli()
	}
	if droppedAt, ok := r.disconnectedAt[userID]; ok {
		return droppedAt.Add(r.disconnectGrace).UnixMilli()
	}
	return 0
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
	ev, ok := r.CheckExpiryEvents()
	if !ok || ev.Result == nil {
		return nil, false
	}
	return ev.Result, true
}

// CheckExpiryEvents enforces turn timeout and disconnect grace expiry.
// In custom rooms, individual players are eliminated and the match continues
// until only one active player remains.
func (r *Room) CheckExpiryEvents() (ExpiryEvent, bool) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.finished {
		return ExpiryEvent{}, false
	}

	now := r.nowFunc()
	if r.isCustomRoomLocked() {
		for userID, droppedAt := range r.disconnectedAt {
			if r.state.IsEliminated(userID) {
				delete(r.disconnectedAt, userID)
				continue
			}
			if now.Sub(droppedAt) >= r.disconnectGrace {
				delete(r.disconnectedAt, userID)
				delete(r.turnDisconnected, userID)
				next, err := game.EliminatePlayer(r.state, userID)
				if err != nil {
					continue
				}
				r.state = next
				r.eliminations = append(r.eliminations, EliminationEvent{
					UserID:    userID,
					AfterTurn: r.state.TurnCount,
					Reason:    "abandon",
					At:        now,
				})
				if next.IsGameOver {
					res := r.finalizeLocked(next.Winner, "abandon", now)
					return ExpiryEvent{
						EliminatedUserID: userID,
						Reason:           "abandon",
						Result:           &res,
					}, true
				}
				return ExpiryEvent{
					EliminatedUserID: userID,
					Reason:           "abandon",
				}, true
			}
		}

		if !now.Before(r.turnDeadline) {
			timedOut := r.state.CurrentPlayer()
			delete(r.disconnectedAt, timedOut)
			delete(r.turnDisconnected, timedOut)
			next, err := game.EliminatePlayer(r.state, timedOut)
			if err != nil {
				return ExpiryEvent{}, false
			}
			r.state = next
			r.eliminations = append(r.eliminations, EliminationEvent{
				UserID:    timedOut,
				AfterTurn: r.state.TurnCount,
				Reason:    "timeout",
				At:        now,
			})
			if next.IsGameOver {
				res := r.finalizeLocked(next.Winner, "timeout", now)
				return ExpiryEvent{
					EliminatedUserID: timedOut,
					Reason:           "timeout",
					Result:           &res,
				}, true
			}
			r.turnDeadline = now.Add(time.Duration(r.cfg.TurnSeconds) * time.Second)
			r.turnDisconnectReset = false
			r.promoteDisconnectedTurnPlayerLocked()
			return ExpiryEvent{
				EliminatedUserID: timedOut,
				Reason:           "timeout",
			}, true
		}
		return ExpiryEvent{}, false
	}

	for userID, droppedAt := range r.disconnectedAt {
		if now.Sub(droppedAt) >= r.disconnectGrace {
			res := r.finalizeLocked(r.opponentOf(userID), "abandon", now)
			return ExpiryEvent{
				EliminatedUserID: userID,
				Reason:           "abandon",
				Result:           &res,
			}, true
		}
	}
	if !now.Before(r.turnDeadline) {
		timedOut := r.state.CurrentPlayer()
		res := r.finalizeLocked(r.opponentOf(timedOut), "timeout", now)
		return ExpiryEvent{
			EliminatedUserID: timedOut,
			Reason:           "timeout",
			Result:           &res,
		}, true
	}
	return ExpiryEvent{}, false
}

// Finish removes a completed match from active tracking and persists the result.
func (m *Manager) Finish(ctx context.Context, matchID string, res Result) error {
	m.mu.Lock()
	r, ok := m.byMatch[matchID]
	if ok {
		delete(m.byMatch, matchID)
		if r.cfg.RoomCode != "" {
			delete(m.byCode, r.cfg.RoomCode)
		}
		for _, p := range r.cfg.Players {
			if m.byUser[p.UserID] == r {
				delete(m.byUser, p.UserID)
			}
			if m.bySpectator[p.UserID] == r {
				delete(m.bySpectator, p.UserID)
			}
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
	var deadlines map[string]int64
	if len(r.disconnectedAt) > 0 || len(r.turnDisconnected) > 0 {
		deadlines = make(map[string]int64, len(r.disconnectedAt)+len(r.turnDisconnected))
		for id, droppedAt := range r.disconnectedAt {
			deadlines[id] = droppedAt.Add(r.disconnectGrace).UnixMilli()
		}
		for id, active := range r.turnDisconnected {
			if active {
				deadlines[id] = r.turnDeadline.UnixMilli()
			}
		}
	}
	return Snapshot{
		MatchID:                 r.cfg.MatchID,
		Mode:                    r.cfg.Mode,
		RoomCode:                r.cfg.RoomCode,
		HostID:                  r.cfg.HostID,
		TurnSeconds:             r.cfg.TurnSeconds,
		TurnDeadlineMS:          r.turnDeadline.UnixMilli(),
		ServerNowMS:             r.nowFunc().UnixMilli(),
		DisconnectedDeadlinesMS: deadlines,
		Players:                 slices.Clone(r.cfg.Players),
		State:                   r.state.Clone(),
		EndReason:               r.endReason,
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
	if r.state.IsEliminated(userID) {
		return nil, nil, ErrPlayerEliminated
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
	r.turnDisconnectReset = false
	for _, elimID := range final.EliminatedPlayers {
		delete(r.disconnectedAt, elimID)
		delete(r.turnDisconnected, elimID)
	}
	if !final.IsGameOver && r.isCustomRoomLocked() {
		r.promoteDisconnectedTurnPlayerLocked()
	}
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
// For multi-player custom rooms where more than one player remains, prefer ResignOrEliminate.
func (r *Room) Resign(userID string) (Result, error) {
	completed, err := r.ResignOrEliminate(userID)
	if err != nil {
		return Result{}, err
	}
	if completed == nil {
		return Result{}, ErrPlayerEliminated
	}
	return *completed, nil
}

// ResignOrEliminate handles resignation in both 1v1 and custom multi-player rooms.
// Returns a non-nil Result iff the match concluded.
func (r *Room) ResignOrEliminate(userID string) (*Result, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if r.finished {
		return nil, ErrMatchFinished
	}
	if !r.hasPlayer(userID) {
		return nil, ErrNotInRoom
	}
	if r.state.IsEliminated(userID) {
		return nil, ErrPlayerEliminated
	}

	now := r.nowFunc()
	delete(r.disconnectedAt, userID)
	delete(r.turnDisconnected, userID)

	if r.isCustomRoomLocked() {
		next, err := game.EliminatePlayer(r.state, userID)
		if err != nil {
			return nil, err
		}
		wasTurn := r.state.CurrentPlayer() == userID
		r.state = next
		r.eliminations = append(r.eliminations, EliminationEvent{
			UserID:    userID,
			AfterTurn: r.state.TurnCount,
			Reason:    "resign",
			At:        now,
		})
		if next.IsGameOver {
			res := r.finalizeLocked(next.Winner, "resign", now)
			return &res, nil
		}
		if wasTurn {
			r.turnDeadline = now.Add(time.Duration(r.cfg.TurnSeconds) * time.Second)
			r.turnDisconnectReset = false
			r.promoteDisconnectedTurnPlayerLocked()
		}
		return nil, nil
	}

	winnerID := r.opponentOf(userID)
	res := r.finalizeLocked(winnerID, "resign", now)
	return &res, nil
}

// MarkDisconnected starts the disconnect grace timer for userID.
// In custom rooms:
//   - Eliminated spectators are ignored completely.
//   - Disconnecting during one's own turn resets the turn timer to the full
//     host-selected duration (once per disconnect episode).
//   - Disconnecting off-turn starts a 1-minute reconnect window.
func (r *Room) MarkDisconnected(userID string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if !r.hasPlayer(userID) {
		return ErrNotInRoom
	}
	if r.finished || r.state.IsEliminated(userID) {
		return nil
	}

	now := r.nowFunc()
	if r.isCustomRoomLocked() {
		if r.state.CurrentPlayer() == userID {
			if !r.turnDisconnected[userID] {
				r.turnDisconnected[userID] = true
				delete(r.disconnectedAt, userID)
				if !r.turnDisconnectReset {
					r.turnDisconnectReset = true
					r.turnDeadline = now.Add(time.Duration(r.cfg.TurnSeconds) * time.Second)
				}
			}
			return nil
		}
		if _, already := r.disconnectedAt[userID]; !already {
			r.disconnectedAt[userID] = now
		}
		return nil
	}

	if _, already := r.disconnectedAt[userID]; !already {
		r.disconnectedAt[userID] = now
	}
	return nil
}

// MarkReconnected clears the disconnect grace timer for userID without resetting
// an already-running turn clock.
func (r *Room) MarkReconnected(userID string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if !r.hasPlayer(userID) {
		return ErrNotInRoom
	}
	delete(r.disconnectedAt, userID)
	delete(r.turnDisconnected, userID)
	return nil
}

func (r *Room) isCustomRoomLocked() bool {
	return r.cfg.RoomCode != ""
}

func (r *Room) promoteDisconnectedTurnPlayerLocked() {
	activeID := r.state.CurrentPlayer()
	if _, offTurn := r.disconnectedAt[activeID]; offTurn {
		delete(r.disconnectedAt, activeID)
		r.turnDisconnected[activeID] = true
	}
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
		MatchID:      r.cfg.MatchID,
		Mode:         r.cfg.Mode,
		WinnerID:     winnerID,
		EndReason:    reason,
		TurnCount:    r.state.TurnCount,
		Players:      results,
		Moves:        slices.Clone(r.moves),
		Eliminations: slices.Clone(r.eliminations),
		StartedAt:    r.startedAt,
		FinishedAt:   finishedAt,
	}
}
