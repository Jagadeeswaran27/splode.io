package server

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/lobby"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

const customRoomStartDelay = 3 * time.Second

type wsRoomCreatePayload struct {
	Mode        string `json:"mode,omitempty"`
	MaxPlayers  int    `json:"max_players"`
	Rows        int    `json:"rows"`
	Cols        int    `json:"cols"`
	TurnSeconds int    `json:"turn_seconds"`
}

type wsRoomCodePayload struct {
	Code string `json:"code"`
}

func (s *server) handleActiveRoom(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}

	snap, exists := s.lobbies.GetByUser(user.ID)
	if !exists {
		s.writeJSON(w, http.StatusNotFound, errorResponse{Error: "no active room"})
		return
	}
	s.writeJSON(w, http.StatusOK, snap)
}

func (s *Server) handleWSRoomCreate(ctx context.Context, client *wsConn, user *supabase.User, raw json.RawMessage) {
	var req wsRoomCreatePayload
	if len(raw) > 0 {
		if err := json.Unmarshal(raw, &req); err != nil {
			_ = client.send(ctx, "error", map[string]string{
				"code":    "bad_payload",
				"message": "invalid room.create payload",
			})
			return
		}
	}

	// Custom rooms must always be unranked.
	if req.Mode != "" && req.Mode != "casual" {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "ranked_not_allowed",
			"message": "custom rooms are always unranked",
		})
		return
	}

	if active, exists := s.rooms.GetByUser(user.ID); exists {
		_ = client.send(ctx, "match.state", map[string]any{"snapshot": active.Snapshot()})
		return
	}

	s.matchmaker.Cancel(user.ID)

	username, rating, err := s.loadPlayerProfile(ctx, user.ID)
	if err != nil {
		s.logger.ErrorContext(ctx, "ws failed to load room host profile", "user_id", user.ID, "err", err)
		_ = client.send(ctx, "error", map[string]string{
			"code":    "profile_unavailable",
			"message": "failed to load player profile",
		})
		return
	}

	cfg := lobby.Config{
		MaxPlayers:  req.MaxPlayers,
		Rows:        req.Rows,
		Cols:        req.Cols,
		TurnSeconds: req.TurnSeconds,
	}
	if cfg.MaxPlayers == 0 {
		cfg.MaxPlayers = 2
	}
	if cfg.Rows == 0 && cfg.Cols == 0 {
		cfg.Rows, cfg.Cols = 9, 6
	}
	if cfg.TurnSeconds == 0 {
		cfg.TurnSeconds = 30
	}

	snap, err := s.lobbies.Create(lobby.Player{
		UserID:   user.ID,
		Username: username,
		Rating:   rating,
	}, cfg)
	if err != nil {
		code := "room_create_failed"
		if errors.Is(err, lobby.ErrAlreadyInLobby) {
			code = "already_in_room"
		} else if errors.Is(err, lobby.ErrInvalidConfig) {
			code = "invalid_room_config"
		}
		_ = client.send(ctx, "error", map[string]string{
			"code":    code,
			"message": err.Error(),
		})
		return
	}

	s.rooms.DetachSpectator(user.ID)
	_ = client.send(ctx, "room.updated", map[string]any{"lobby": snap})
}

func (s *Server) handleWSRoomJoin(ctx context.Context, client *wsConn, user *supabase.User, raw json.RawMessage) {
	var req wsRoomCodePayload
	if err := json.Unmarshal(raw, &req); err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "bad_payload",
			"message": "invalid room.join payload",
		})
		return
	}

	if active, exists := s.rooms.GetByUser(user.ID); exists {
		_ = client.send(ctx, "match.state", map[string]any{"snapshot": active.Snapshot()})
		return
	}

	s.matchmaker.Cancel(user.ID)

	username, rating, err := s.loadPlayerProfile(ctx, user.ID)
	if err != nil {
		s.logger.ErrorContext(ctx, "ws failed to load room player profile", "user_id", user.ID, "err", err)
		_ = client.send(ctx, "error", map[string]string{
			"code":    "profile_unavailable",
			"message": "failed to load player profile",
		})
		return
	}

	snap, err := s.lobbies.Join(req.Code, lobby.Player{
		UserID:   user.ID,
		Username: username,
		Rating:   rating,
	})
	if err != nil {
		if errors.Is(err, lobby.ErrLobbyNotFound) {
			if specRoom, ok := s.rooms.AttachSpectator(req.Code, user.ID); ok {
				_ = client.send(ctx, "match.state", map[string]any{"snapshot": specRoom.Snapshot()})
				return
			}
		}
		code := "room_join_failed"
		switch {
		case errors.Is(err, lobby.ErrInvalidCode):
			code = "invalid_room_code"
		case errors.Is(err, lobby.ErrLobbyNotFound):
			code = "room_not_found"
		case errors.Is(err, lobby.ErrLobbyFull):
			code = "room_full"
		case errors.Is(err, lobby.ErrAlreadyInLobby):
			code = "already_in_room"
		}
		_ = client.send(ctx, "error", map[string]string{
			"code":    code,
			"message": err.Error(),
		})
		return
	}

	s.rooms.DetachSpectator(user.ID)
	s.broadcastLobby(ctx, snap, "room.updated", map[string]any{"lobby": snap})
}

func (s *Server) handleWSRoomLeave(ctx context.Context, client *wsConn, userID string) {
	updated, code, closed, ok := s.lobbies.Leave(userID)
	if !ok {
		return
	}
	_ = client.send(ctx, "room.left", map[string]any{"code": code})
	if !closed {
		s.broadcastLobby(ctx, updated, "room.updated", map[string]any{"lobby": updated})
	}
}

func (s *Server) leaveLobbyIfJoined(ctx context.Context, userID string) {
	updated, code, closed, ok := s.lobbies.Leave(userID)
	if !ok {
		return
	}
	s.broadcast(ctx, []string{userID}, "room.left", map[string]any{"code": code})
	if !closed {
		s.broadcastLobby(ctx, updated, "room.updated", map[string]any{"lobby": updated})
	}
}

func (s *Server) handleWSRoomStart(ctx context.Context, client *wsConn, userID string, raw json.RawMessage) {
	var req wsRoomCodePayload
	if err := json.Unmarshal(raw, &req); err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "bad_payload",
			"message": "invalid room.start payload",
		})
		return
	}

	snap, err := s.lobbies.Start(req.Code, userID)
	if err != nil {
		code := "room_start_failed"
		switch {
		case errors.Is(err, lobby.ErrNotHost):
			code = "not_host"
		case errors.Is(err, lobby.ErrNotEnoughPlayers):
			code = "not_enough_players"
		case errors.Is(err, lobby.ErrLobbyNotFound):
			code = "room_not_found"
		case errors.Is(err, lobby.ErrInvalidCode):
			code = "invalid_room_code"
		}
		_ = client.send(ctx, "error", map[string]string{
			"code":    code,
			"message": err.Error(),
		})
		return
	}

	matchID, err := newUUID()
	if err != nil {
		s.lobbies.Restore(snap)
		_ = client.send(ctx, "error", map[string]string{
			"code":    "room_start_failed",
			"message": "failed to generate match id",
		})
		return
	}

	players := make([]room.Player, len(snap.Players))
	for i, p := range snap.Players {
		players[i] = room.Player{
			UserID:    p.UserID,
			Username:  p.Username,
			SeatIndex: i,
			Color:     p.Color,
			Rating:    p.Rating,
		}
	}

	cfg := room.Config{
		MatchID:         matchID,
		Mode:            "casual",
		RoomCode:        snap.Code,
		HostID:          snap.HostID,
		Rows:            snap.Rows,
		Cols:            snap.Cols,
		TurnSeconds:     snap.TurnSeconds,
		StartDelay:      customRoomStartDelay,
		DisconnectGrace: room.CustomRoomOffTurnGrace,
		Players:         players,
	}

	if s.store != nil {
		if err := s.store.CreateMatch(ctx, cfg); err != nil {
			s.lobbies.Restore(snap)
			s.logger.ErrorContext(ctx, "failed to persist custom room match", "code", snap.Code, "err", err)
			_ = client.send(ctx, "error", map[string]string{
				"code":    "room_start_failed",
				"message": "failed to start room match",
			})
			return
		}
	}

	r, err := s.rooms.Create(cfg)
	if err != nil {
		s.lobbies.Restore(snap)
		_ = client.send(ctx, "error", map[string]string{
			"code":    "room_start_failed",
			"message": err.Error(),
		})
		return
	}

	s.logger.InfoContext(
		ctx,
		"custom room match started",
		"match_id", matchID,
		"room_code", snap.Code,
		"host_id", snap.HostID,
		"player_count", len(players),
	)
	s.broadcastMatchFound(r)
}

func (s *Server) sweepExpiredLobbies(ctx context.Context) {
	res := s.lobbies.SweepExpired()
	for _, closed := range res.Closed {
		s.broadcastLobby(ctx, closed, "room.closed", map[string]any{
			"code":   closed.Code,
			"reason": "expired",
		})
	}
	for _, updated := range res.Updated {
		s.broadcastLobby(ctx, updated, "room.updated", map[string]any{
			"lobby": updated,
		})
	}
}

func (s *Server) broadcastLobby(ctx context.Context, snap lobby.Snapshot, msgType string, payload any) {
	ids := make([]string, len(snap.Players))
	for i, p := range snap.Players {
		ids[i] = p.UserID
	}
	s.broadcast(ctx, ids, msgType, payload)
}

func (s *Server) loadPlayerProfile(ctx context.Context, userID string) (string, int, error) {
	if s.store == nil {
		return "Player", 1200, nil
	}
	if summaryStore, ok := s.store.(interface {
		GetProfileSummary(ctx context.Context, userID string) (string, int, error)
	}); ok {
		return summaryStore.GetProfileSummary(ctx, userID)
	}
	bp, err := s.store.GetProfileRating(ctx, userID)
	if err != nil {
		return "", 0, err
	}
	return "Player", bp, nil
}
