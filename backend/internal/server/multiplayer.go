package server

import (
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/game"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

const (
	maxRequestBytes = 64 << 10 // 64 KiB cap for incoming JSON bodies
	colorPlayerOne  = "#D4A44C"
	colorPlayerTwo  = "#F5F0E8"
)

// MatchStore defines the persistence methods needed for multiplayer endpoints.
type MatchStore interface {
	GetProfileRating(ctx context.Context, userID string) (int, error)
	CreateMatch(ctx context.Context, cfg room.Config) error
}

type queueJoinRequest struct {
	Mode        string `json:"mode"`
	Rows        int    `json:"rows"`
	Cols        int    `json:"cols"`
	TurnSeconds int    `json:"turn_seconds"`
}

type queueStatusResponse struct {
	Status    string         `json:"status"` // "idle", "queued", or "matched"
	QueueSize int            `json:"queue_size,omitempty"`
	MatchID   string         `json:"match_id,omitempty"`
	Match     *room.Snapshot `json:"match,omitempty"`
}

type moveRequest struct {
	Row        int `json:"row"`
	Col        int `json:"col"`
	TurnNumber int `json:"turn_number"`
}

type moveResponse struct {
	Frames   []game.State  `json:"frames"`
	Snapshot room.Snapshot `json:"snapshot"`
	Result   *room.Result  `json:"result,omitempty"`
}

func (s *server) requireUser(w http.ResponseWriter, r *http.Request) (*supabase.User, bool) {
	if s.supabase == nil {
		s.writeJSON(w, http.StatusServiceUnavailable, errorResponse{
			Error: "supabase not configured",
		})
		return nil, false
	}

	token, ok := bearerToken(r.Header.Get("Authorization"))
	if !ok {
		s.writeJSON(w, http.StatusUnauthorized, errorResponse{
			Error: "missing or invalid Authorization header",
		})
		return nil, false
	}

	user, err := s.supabase.GetUser(r.Context(), token)
	if err != nil {
		if errors.Is(err, supabase.ErrUnauthorized) {
			s.writeJSON(w, http.StatusUnauthorized, errorResponse{
				Error: "unauthorized",
			})
			return nil, false
		}
		s.logger.ErrorContext(r.Context(), "supabase get user failed", "err", err)
		s.writeJSON(w, http.StatusBadGateway, errorResponse{
			Error: "failed to verify user",
		})
		return nil, false
	}
	return user, true
}

func (s *server) handleQueueJoin(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}

	var req queueJoinRequest
	if err := decodeJSON(w, r, &req); err != nil {
		s.writeJSON(w, http.StatusBadRequest, errorResponse{Error: err.Error()})
		return
	}
	pool, err := normalizePool(req)
	if err != nil {
		s.writeJSON(w, http.StatusBadRequest, errorResponse{Error: err.Error()})
		return
	}

	if active, exists := s.rooms.GetByUser(user.ID); exists {
		snap := active.Snapshot()
		s.writeJSON(w, http.StatusConflict, queueStatusResponse{
			Status:  "matched",
			MatchID: snap.MatchID,
			Match:   &snap,
		})
		return
	}

	rating := 1200
	if s.store != nil {
		fetched, err := s.store.GetProfileRating(r.Context(), user.ID)
		if err != nil {
			s.logger.ErrorContext(r.Context(), "failed to fetch player rating", "user_id", user.ID, "err", err)
			s.writeJSON(w, http.StatusBadGateway, errorResponse{Error: "failed to load player rating"})
			return
		}
		rating = fetched
	}

	if err := s.matchmaker.Enqueue(user.ID, rating, pool); err != nil {
		if errors.Is(err, matchmaker.ErrAlreadyQueued) {
			s.writeJSON(w, http.StatusConflict, errorResponse{Error: "already queued"})
			return
		}
		s.writeJSON(w, http.StatusInternalServerError, errorResponse{Error: "failed to join queue"})
		return
	}

	s.rooms.DetachSpectator(user.ID)
	// Attempt immediate pairing so the second player gets the match snapshot directly.
	if err := s.pairWaitingPlayers(r.Context()); err != nil {
		s.logger.ErrorContext(r.Context(), "failed to pair queued players", "err", err)
	}

	if active, exists := s.rooms.GetByUser(user.ID); exists {
		snap := active.Snapshot()
		s.writeJSON(w, http.StatusOK, queueStatusResponse{
			Status:  "matched",
			MatchID: snap.MatchID,
			Match:   &snap,
		})
		return
	}

	s.writeJSON(w, http.StatusAccepted, queueStatusResponse{
		Status:    "queued",
		QueueSize: s.matchmaker.QueueSize(),
	})
}

func (s *server) handleQueueCancel(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}
	s.matchmaker.Cancel(user.ID)
	s.writeJSON(w, http.StatusOK, queueStatusResponse{Status: "idle"})
}

func (s *server) handleQueueStatus(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}

	if active, exists := s.rooms.GetByUser(user.ID); exists {
		snap := active.Snapshot()
		s.writeJSON(w, http.StatusOK, queueStatusResponse{
			Status:  "matched",
			MatchID: snap.MatchID,
			Match:   &snap,
		})
		return
	}

	if s.matchmaker.IsQueued(user.ID) {
		s.writeJSON(w, http.StatusOK, queueStatusResponse{
			Status:    "queued",
			QueueSize: s.matchmaker.QueueSize(),
		})
		return
	}

	s.writeJSON(w, http.StatusOK, queueStatusResponse{
		Status: "idle",
	})
}

func (s *server) handleActiveMatch(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}

	active, exists := s.rooms.GetByUser(user.ID)
	if !exists {
		active, exists = s.rooms.GetSpectating(user.ID)
	}
	if !exists {
		s.writeJSON(w, http.StatusNotFound, errorResponse{Error: "no active match"})
		return
	}
	s.writeJSON(w, http.StatusOK, active.Snapshot())
}

func (s *server) handleGetMatch(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}

	matchID := r.PathValue("id")
	active, exists := s.rooms.Get(matchID)
	if !exists {
		s.writeJSON(w, http.StatusNotFound, errorResponse{Error: "match not found"})
		return
	}

	snap := active.Snapshot()
	if !hasParticipant(snap.Players, user.ID) {
		s.writeJSON(w, http.StatusForbidden, errorResponse{Error: "not a participant"})
		return
	}
	s.writeJSON(w, http.StatusOK, snap)
}

func (s *server) handleSubmitMove(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}

	matchID := r.PathValue("id")
	active, exists := s.rooms.Get(matchID)
	if !exists {
		s.writeJSON(w, http.StatusNotFound, errorResponse{Error: "match not found"})
		return
	}

	var req moveRequest
	if err := decodeJSON(w, r, &req); err != nil {
		s.writeJSON(w, http.StatusBadRequest, errorResponse{Error: err.Error()})
		return
	}

	frames, completed, err := active.ApplyMove(user.ID, req.Row, req.Col, req.TurnNumber)
	if err != nil {
		switch {
		case errors.Is(err, room.ErrNotInRoom):
			s.writeJSON(w, http.StatusForbidden, errorResponse{Error: err.Error()})
		case errors.Is(err, room.ErrStaleTurn), errors.Is(err, room.ErrMatchFinished), errors.Is(err, game.ErrWrongTurn):
			s.writeJSON(w, http.StatusConflict, errorResponse{Error: err.Error()})
		case errors.Is(err, game.ErrOutOfBounds), errors.Is(err, game.ErrCellOccupied):
			s.writeJSON(w, http.StatusBadRequest, errorResponse{Error: err.Error()})
		default:
			s.writeJSON(w, http.StatusBadRequest, errorResponse{Error: err.Error()})
		}
		return
	}

	snap := active.Snapshot()
	if completed != nil {
		if err := s.rooms.Finish(r.Context(), matchID, *completed); err != nil {
			s.logger.ErrorContext(r.Context(), "failed to persist match result", "match_id", matchID, "err", err)
		}
	}

	s.writeJSON(w, http.StatusOK, moveResponse{
		Frames:   frames,
		Snapshot: snap,
		Result:   completed,
	})
}

func (s *server) handleResign(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}

	matchID := r.PathValue("id")
	active, exists := s.rooms.Get(matchID)
	if !exists {
		s.writeJSON(w, http.StatusNotFound, errorResponse{Error: "match not found"})
		return
	}

	res, err := active.Resign(user.ID)
	if err != nil {
		switch {
		case errors.Is(err, room.ErrNotInRoom):
			s.writeJSON(w, http.StatusForbidden, errorResponse{Error: err.Error()})
		case errors.Is(err, room.ErrMatchFinished):
			s.writeJSON(w, http.StatusConflict, errorResponse{Error: err.Error()})
		default:
			s.writeJSON(w, http.StatusBadRequest, errorResponse{Error: err.Error()})
		}
		return
	}

	if err := s.rooms.Finish(r.Context(), matchID, res); err != nil {
		s.logger.ErrorContext(r.Context(), "failed to persist resigned match", "match_id", matchID, "err", err)
	}
	s.writeJSON(w, http.StatusOK, res)
}

func (s *server) pairWaitingPlayers(ctx context.Context) error {
	matches := s.matchmaker.MatchOnce()
	for _, m := range matches {
		matchID, err := newUUID()
		if err != nil {
			return fmt.Errorf("generate match id: %w", err)
		}

		playerA, playerB := m.PlayerA, m.PlayerB
		if coinFlip() {
			playerA, playerB = playerB, playerA
		}

		// Give Player 1 their full turn clock after the client's 5s VS reveal.
		const matchStartDelay = 5 * time.Second

		cfg := room.Config{
			MatchID:     matchID,
			Mode:        m.Pool.Mode,
			Rows:        m.Pool.Rows,
			Cols:        m.Pool.Cols,
			TurnSeconds: m.Pool.TurnSeconds,
			StartDelay:  matchStartDelay,
			Players: []room.Player{
				{UserID: playerA.UserID, Username: playerA.Username, SeatIndex: 0, Color: colorPlayerOne, Rating: playerA.Rating},
				{UserID: playerB.UserID, Username: playerB.Username, SeatIndex: 1, Color: colorPlayerTwo, Rating: playerB.Rating},
			},
		}

		if s.store != nil {
			if err := s.store.CreateMatch(ctx, cfg); err != nil {
				// Put players back if DB creation fails so they aren't silently dropped.
				_ = s.matchmaker.Enqueue(m.PlayerA.UserID, m.PlayerA.Rating, m.Pool, m.PlayerA.Username)
				_ = s.matchmaker.Enqueue(m.PlayerB.UserID, m.PlayerB.Rating, m.Pool, m.PlayerB.Username)
				return fmt.Errorf("persist new match %s: %w", matchID, err)
			}
		}

		r, err := s.rooms.Create(cfg)
		if err != nil {
			return fmt.Errorf("create room %s: %w", matchID, err)
		}

		if s.onMatchCreated != nil {
			s.onMatchCreated(r)
		}

		s.logger.InfoContext(
			ctx,
			"match created",
			"match_id", matchID,
			"mode", cfg.Mode,
			"player_a", playerA.UserID,
			"player_b", playerB.UserID,
		)
	}
	return nil
}

// RunMatchmaker ticks every second to pair waiting players as BP search windows expand
// and to finalize matches whose turn clock or disconnect grace window has expired.
func (s *server) RunMatchmaker(ctx context.Context) {
	ticker := time.NewTicker(time.Second)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if err := s.pairWaitingPlayers(ctx); err != nil {
				s.logger.ErrorContext(ctx, "matchmaker tick failed", "err", err)
			}
			s.sweepExpiredRooms(ctx)
			s.sweepExpiredLobbies(ctx)
			s.sweepExpiredChallenges(ctx)
		}
	}
}

func (s *server) sweepExpiredRooms(ctx context.Context) {
	for _, r := range s.rooms.ActiveRooms() {
		ev, expired := r.CheckExpiryEvents()
		if !expired {
			continue
		}
		snap := r.Snapshot()
		if ev.Result != nil {
			audience := s.rooms.AudienceIDs(r)
			if err := s.rooms.Finish(ctx, r.MatchID(), *ev.Result); err != nil {
				s.logger.ErrorContext(ctx, "failed to persist expired match", "match_id", r.MatchID(), "reason", ev.Result.EndReason, "err", err)
			}
			s.broadcastMatchOver(audience, *ev.Result, snap)
			continue
		}
		detached := s.rooms.SyncEliminated(r)
		if len(detached) > 0 {
			go s.notifyPlayersPresence(detached, "")
		}
		s.broadcast(ctx, s.rooms.AudienceIDs(r), "match.player_eliminated", map[string]any{
			"user_id":  ev.EliminatedUserID,
			"reason":   ev.Reason,
			"snapshot": snap,
		})
	}
}

func coinFlip() bool {
	var b [1]byte
	if _, err := rand.Read(b[:]); err != nil {
		return false
	}
	return b[0]&1 == 1
}

func normalizePool(req queueJoinRequest) (matchmaker.PoolKey, error) {
	mode := req.Mode
	if mode == "" {
		mode = "ranked"
	}
	if mode != "ranked" && mode != "casual" {
		return matchmaker.PoolKey{}, errors.New("mode must be 'ranked' or 'casual'")
	}

	rows, cols := req.Rows, req.Cols
	if rows == 0 && cols == 0 {
		rows, cols = 9, 6
	}
	validBoard := (rows == 6 && cols == 4) || (rows == 9 && cols == 6) || (rows == 12 && cols == 8)
	if !validBoard {
		return matchmaker.PoolKey{}, errors.New("board size must be 6x4, 9x6, or 12x8")
	}

	turnSeconds := req.TurnSeconds
	if turnSeconds == 0 {
		turnSeconds = 30
	}
	if turnSeconds < 5 || turnSeconds > 300 {
		return matchmaker.PoolKey{}, errors.New("turn_seconds must be between 5 and 300")
	}

	return matchmaker.PoolKey{
		Mode:        mode,
		Rows:        rows,
		Cols:        cols,
		TurnSeconds: turnSeconds,
	}, nil
}

func hasParticipant(players []room.Player, userID string) bool {
	for _, p := range players {
		if p.UserID == userID {
			return true
		}
	}
	return false
}

func decodeJSON(w http.ResponseWriter, r *http.Request, dst any) error {
	r.Body = http.MaxBytesReader(w, r.Body, maxRequestBytes)
	dec := json.NewDecoder(r.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(dst); err != nil {
		if errors.Is(err, io.EOF) {
			return nil
		}
		return fmt.Errorf("invalid JSON body: %w", err)
	}
	return nil
}

func newUUID() (string, error) {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	b[6] = (b[6] & 0x0f) | 0x40 // version 4
	b[8] = (b[8] & 0x3f) | 0x80 // RFC 4122 variant
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16]), nil
}
