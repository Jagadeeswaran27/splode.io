package server

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/coder/websocket"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/game"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

const (
	wsReadLimitBytes       = 64 << 10
	wsWriteTimeout         = 5 * time.Second
	wsPingInterval         = 10 * time.Second
	wsCloseSessionReplaced = websocket.StatusCode(4001)
)

// wsEnvelope is the JSON wire format shared by both directions of the WebSocket protocol.
type wsEnvelope struct {
	Type    string          `json:"type"`
	Payload json.RawMessage `json:"payload,omitempty"`
}

type wsConn struct {
	userID   string
	conn     *websocket.Conn
	writeMu  sync.Mutex
	replaced bool
}

func (c *wsConn) send(ctx context.Context, msgType string, payload any) error {
	var rawPayload json.RawMessage
	if payload != nil {
		b, err := json.Marshal(payload)
		if err != nil {
			return err
		}
		rawPayload = b
	}

	envBytes, err := json.Marshal(wsEnvelope{
		Type:    msgType,
		Payload: rawPayload,
	})
	if err != nil {
		return err
	}

	writeCtx, cancel := context.WithTimeout(ctx, wsWriteTimeout)
	defer cancel()

	c.writeMu.Lock()
	defer c.writeMu.Unlock()
	return c.conn.Write(writeCtx, websocket.MessageText, envBytes)
}

func (s *Server) handleWS(w http.ResponseWriter, r *http.Request) {
	if s.supabase == nil {
		s.writeJSON(w, http.StatusServiceUnavailable, errorResponse{Error: "supabase not configured"})
		return
	}

	token := wsTokenFromRequest(r)
	if token == "" {
		s.writeJSON(w, http.StatusUnauthorized, errorResponse{Error: "missing access token"})
		return
	}

	user, err := s.supabase.GetUser(r.Context(), token)
	if err != nil {
		if errors.Is(err, supabase.ErrUnauthorized) {
			s.writeJSON(w, http.StatusUnauthorized, errorResponse{Error: "unauthorized"})
			return
		}
		s.logger.ErrorContext(r.Context(), "ws auth failed", "err", err)
		s.writeJSON(w, http.StatusBadGateway, errorResponse{Error: "failed to verify user"})
		return
	}

	conn, err := websocket.Accept(w, r, &websocket.AcceptOptions{
		// In production, restrict OriginPatterns to your deployed web origin(s).
		OriginPatterns: []string{"*"},
	})
	if err != nil {
		s.logger.WarnContext(r.Context(), "ws accept failed", "err", err)
		return
	}
	conn.SetReadLimit(wsReadLimitBytes)

	client := &wsConn{
		userID: user.ID,
		conn:   conn,
	}
	s.registerWSClient(client)
	defer s.unregisterWSClient(client)

	ctx, cancel := context.WithCancel(r.Context())
	defer cancel()

	// Send periodic keepalive pings to detect dead mobile sockets promptly.
	go s.wsPingLoop(ctx, client)

	// On connect/reconnect, immediately resync active match, waiting lobby, or spectated room.
	if active, exists := s.rooms.GetByUser(user.ID); exists {
		_ = active.MarkReconnected(user.ID)
		snap := active.Snapshot()
		_ = client.send(ctx, "match.state", map[string]any{"snapshot": snap})
		if !active.IsEliminated(user.ID) {
			s.sendToOpponents(ctx, s.rooms.AudienceIDs(active), user.ID, "match.opponent_reconnected", map[string]any{
				"match_id": active.MatchID(),
				"user_id":  user.ID,
			})
		}
	} else if activeLobby, exists := s.lobbies.GetByUser(user.ID); exists {
		s.lobbies.MarkReconnected(user.ID)
		_ = client.send(ctx, "room.updated", map[string]any{"lobby": activeLobby})
	} else if specRoom, exists := s.rooms.GetSpectating(user.ID); exists {
		_ = client.send(ctx, "match.state", map[string]any{"snapshot": specRoom.Snapshot()})
	} else {
		status := "idle"
		if s.matchmaker.IsQueued(user.ID) {
			status = "queued"
		}
		_ = client.send(ctx, "queue.status", map[string]any{
			"status":     status,
			"queue_size": s.matchmaker.QueueSize(),
		})
		s.replayPendingChallenge(ctx, client)
	}

	for {
		_, data, err := conn.Read(ctx)
		if err != nil {
			return
		}
		s.handleWSMessage(ctx, client, user, data)
	}
}

func (s *Server) wsPingLoop(ctx context.Context, client *wsConn) {
	ticker := time.NewTicker(wsPingInterval)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			pingCtx, cancel := context.WithTimeout(ctx, wsWriteTimeout)
			err := client.conn.Ping(pingCtx)
			cancel()
			if err != nil {
				_ = client.conn.Close(websocket.StatusGoingAway, "ping timeout")
				return
			}
		}
	}
}

func (s *Server) handleWSMessage(ctx context.Context, client *wsConn, user *supabase.User, data []byte) {
	var env wsEnvelope
	if err := json.Unmarshal(data, &env); err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "bad_json",
			"message": "invalid message format",
		})
		return
	}

	switch env.Type {
	case "queue.join":
		s.handleWSQueueJoin(ctx, client, user, env.Payload)
	case "queue.cancel":
		s.matchmaker.Cancel(user.ID)
		_ = client.send(ctx, "queue.status", map[string]any{
			"status":     "idle",
			"queue_size": s.matchmaker.QueueSize(),
		})
	case "match.move":
		s.handleWSMove(ctx, client, user.ID, env.Payload)
	case "match.resign":
		s.handleWSResign(ctx, client, user.ID, env.Payload)
	case "room.create":
		s.handleWSRoomCreate(ctx, client, user, env.Payload)
	case "room.join":
		s.handleWSRoomJoin(ctx, client, user, env.Payload)
	case "room.leave":
		s.handleWSRoomLeave(ctx, client, user.ID)
	case "room.start":
		s.handleWSRoomStart(ctx, client, user.ID, env.Payload)
	case "presence.subscribe":
		s.handleWSPresenceSubscribe(ctx, client)
	case "challenge.send":
		s.handleWSChallengeSend(ctx, client, user.ID, env.Payload)
	case "challenge.respond":
		s.handleWSChallengeRespond(ctx, client, user.ID, env.Payload)
	case "challenge.cancel":
		s.handleWSChallengeCancel(ctx, client, user.ID, env.Payload)
	case "match.emote":
		s.handleWSEmote(ctx, client, user.ID, env.Payload)
	default:
		_ = client.send(ctx, "error", map[string]string{
			"code":    "unknown_type",
			"message": "unsupported event type",
		})
	}
}

func (s *Server) handleWSQueueJoin(ctx context.Context, client *wsConn, user *supabase.User, raw json.RawMessage) {
	var req queueJoinRequest
	if len(raw) > 0 {
		if err := json.Unmarshal(raw, &req); err != nil {
			_ = client.send(ctx, "error", map[string]string{
				"code":    "bad_payload",
				"message": "invalid queue.join payload",
			})
			return
		}
	}

	pool, err := normalizePool(req)
	if err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "invalid_pool",
			"message": err.Error(),
		})
		return
	}

	if active, exists := s.rooms.GetByUser(user.ID); exists {
		_ = client.send(ctx, "match.state", map[string]any{"snapshot": active.Snapshot()})
		return
	}

	rating := 1200
	username := "Player"
	if s.store != nil {
		if summaryStore, ok := s.store.(interface {
			GetProfileSummary(ctx context.Context, userID string) (string, int, error)
		}); ok {
			name, bp, err := summaryStore.GetProfileSummary(ctx, user.ID)
			if err != nil {
				s.logger.ErrorContext(ctx, "ws failed to fetch player profile", "user_id", user.ID, "err", err)
				_ = client.send(ctx, "error", map[string]string{
					"code":    "rating_unavailable",
					"message": "failed to load player rating",
				})
				return
			}
			username, rating = name, bp
		} else {
			bp, err := s.store.GetProfileRating(ctx, user.ID)
			if err != nil {
				s.logger.ErrorContext(ctx, "ws failed to fetch player rating", "user_id", user.ID, "err", err)
				_ = client.send(ctx, "error", map[string]string{
					"code":    "rating_unavailable",
					"message": "failed to load player rating",
				})
				return
			}
			rating = bp
		}
	}

	if err := s.matchmaker.Enqueue(user.ID, rating, pool, username); err != nil {
		if errors.Is(err, matchmaker.ErrAlreadyQueued) {
			_ = client.send(ctx, "queue.status", map[string]any{
				"status":     "queued",
				"queue_size": s.matchmaker.QueueSize(),
			})
			return
		}
		_ = client.send(ctx, "error", map[string]string{
			"code":    "queue_error",
			"message": "failed to join queue",
		})
		return
	}

	s.rooms.DetachSpectator(user.ID)
	_ = client.send(ctx, "queue.status", map[string]any{
		"status":     "queued",
		"queue_size": s.matchmaker.QueueSize(),
	})

	if err := s.pairWaitingPlayers(ctx); err != nil {
		s.logger.ErrorContext(ctx, "ws pair players failed", "err", err)
	}
}

type wsMovePayload struct {
	MatchID    string `json:"match_id"`
	Row        int    `json:"row"`
	Col        int    `json:"col"`
	TurnNumber int    `json:"turn_number"`
}

func (s *Server) handleWSMove(ctx context.Context, client *wsConn, userID string, raw json.RawMessage) {
	var req wsMovePayload
	if err := json.Unmarshal(raw, &req); err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "bad_payload",
			"message": "invalid match.move payload",
		})
		return
	}

	active, exists := s.rooms.Get(req.MatchID)
	if !exists {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "match_not_found",
			"message": "match not found",
		})
		return
	}

	frames, completed, err := active.ApplyMove(userID, req.Row, req.Col, req.TurnNumber)
	if err != nil {
		code := "invalid_move"
		if errors.Is(err, room.ErrStaleTurn) || errors.Is(err, game.ErrWrongTurn) || errors.Is(err, room.ErrMatchFinished) {
			code = "turn_conflict"
		}
		_ = client.send(ctx, "error", map[string]string{
			"code":    code,
			"message": err.Error(),
		})
		return
	}

	snap := active.Snapshot()
	if completed != nil {
		audience := s.rooms.AudienceIDs(active)
		s.broadcast(ctx, audience, "match.move_applied", map[string]any{
			"frames":   frames,
			"snapshot": snap,
		})
		if err := s.rooms.Finish(ctx, req.MatchID, *completed); err != nil {
			s.logger.ErrorContext(ctx, "ws failed to persist match result", "match_id", req.MatchID, "err", err)
		}
		s.broadcastMatchOver(audience, *completed, snap)
		return
	}
	detached := s.rooms.SyncEliminated(active)
	if len(detached) > 0 {
		go s.notifyPlayersPresence(detached, "")
	}
	audience := s.rooms.AudienceIDs(active)
	s.broadcast(ctx, audience, "match.move_applied", map[string]any{
		"frames":   frames,
		"snapshot": snap,
	})
}

type wsResignPayload struct {
	MatchID string `json:"match_id"`
}

func (s *Server) handleWSResign(ctx context.Context, client *wsConn, userID string, raw json.RawMessage) {
	var req wsResignPayload
	if err := json.Unmarshal(raw, &req); err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "bad_payload",
			"message": "invalid match.resign payload",
		})
		return
	}

	active, exists := s.rooms.Get(req.MatchID)
	if !exists {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "match_not_found",
			"message": "match not found",
		})
		return
	}

	res, err := active.ResignOrEliminate(userID)
	if err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "resign_failed",
			"message": err.Error(),
		})
		return
	}

	snap := active.Snapshot()
	if res == nil {
		detached := s.rooms.SyncEliminated(active)
		if len(detached) > 0 {
			go s.notifyPlayersPresence(detached, "")
		}
		s.broadcast(ctx, s.rooms.AudienceIDs(active), "match.player_eliminated", map[string]any{
			"user_id":  userID,
			"reason":   "resign",
			"snapshot": snap,
		})
		return
	}
	audience := s.rooms.AudienceIDs(active)
	if err := s.rooms.Finish(ctx, req.MatchID, *res); err != nil {
		s.logger.ErrorContext(ctx, "ws failed to persist resigned match", "match_id", req.MatchID, "err", err)
	}
	s.broadcastMatchOver(audience, *res, snap)
}

func (s *Server) registerWSClient(client *wsConn) {
	s.wsMu.Lock()
	old, exists := s.wsClients[client.userID]
	if exists {
		old.replaced = true
	}
	s.wsClients[client.userID] = client
	s.wsMu.Unlock()

	if exists {
		// Drop any stale matchmaking queue from the replaced device so the new
		// session isn't unexpectedly pulled into a match while idle on the menu.
		s.matchmaker.Cancel(client.userID)

		// Notify and close asynchronously so a half-open stale socket can never
		// stall the replacement connection's initial match.state resync.
		go func() {
			ctx, cancel := context.WithTimeout(context.Background(), wsWriteTimeout)
			defer cancel()
			_ = old.send(ctx, "session.replaced", map[string]string{
				"code":    "session_replaced",
				"message": "Your account was connected from another device.",
			})
			_ = old.conn.Close(wsCloseSessionReplaced, "replaced by new session")
		}()
	} else {
		go s.notifyFriendsPresence(context.Background(), client.userID, s.presenceStatusOf(client.userID))
	}
}

func (s *Server) unregisterWSClient(client *wsConn) {
	_ = client.conn.Close(websocket.StatusNormalClosure, "")

	s.wsMu.Lock()
	if client.replaced {
		s.wsMu.Unlock()
		return
	}
	if current, ok := s.wsClients[client.userID]; ok && current == client {
		delete(s.wsClients, client.userID)
	}
	s.wsMu.Unlock()

	s.matchmaker.Cancel(client.userID)
	s.lobbies.MarkDisconnected(client.userID)
	s.cancelUserChallenges(context.Background(), client.userID)
	s.clearEmoteRateLimit(client.userID)
	s.recordLastSeenAsync(client.userID, time.Now())

	if active, exists := s.rooms.GetByUser(client.userID); exists {
		if active.IsEliminated(client.userID) {
			return
		}
		_ = active.MarkDisconnected(client.userID)
		payload := map[string]any{
			"match_id":      active.MatchID(),
			"user_id":       client.userID,
			"grace_seconds": active.DisconnectGraceSeconds(),
		}
		if deadlineMS := active.DisconnectDeadlineMS(client.userID); deadlineMS > 0 {
			payload["deadline_ms"] = deadlineMS
		}
		s.sendToOpponents(context.Background(), s.rooms.AudienceIDs(active), client.userID, "match.opponent_disconnected", payload)
	} else {
		go s.notifyFriendsPresence(context.Background(), client.userID, presenceStatusOffline)
	}
}

func (s *Server) broadcastMatchFound(r *room.Room) {
	playerIDs := r.PlayerIDs()
	s.broadcast(context.Background(), playerIDs, "match.found", map[string]any{
		"snapshot": r.Snapshot(),
	})
	go s.notifyPlayersPresence(playerIDs, presenceStatusInMatch)
}

func (s *Server) broadcastMatchOver(playerIDs []string, res room.Result, snap room.Snapshot) {
	s.broadcast(context.Background(), playerIDs, "match.over", map[string]any{
		"result":   res,
		"snapshot": snap,
	})
	go s.notifyPlayersPresence(playerIDs, "")
}

func (s *Server) broadcast(ctx context.Context, playerIDs []string, msgType string, payload any) {
	s.wsMu.Lock()
	targets := make([]*wsConn, 0, len(playerIDs))
	for _, id := range playerIDs {
		if c, ok := s.wsClients[id]; ok {
			targets = append(targets, c)
		}
	}
	s.wsMu.Unlock()

	for _, c := range targets {
		if err := c.send(ctx, msgType, payload); err != nil {
			s.logger.WarnContext(ctx, "ws send failed", "user_id", c.userID, "type", msgType, "err", err)
		}
	}
}

func (s *Server) sendToOpponents(ctx context.Context, playerIDs []string, senderID, msgType string, payload any) {
	opponents := make([]string, 0, len(playerIDs))
	for _, id := range playerIDs {
		if id != senderID {
			opponents = append(opponents, id)
		}
	}
	s.broadcast(ctx, opponents, msgType, payload)
}

func wsTokenFromRequest(r *http.Request) string {
	if token, ok := bearerToken(r.Header.Get("Authorization")); ok {
		return token
	}
	return strings.TrimSpace(r.URL.Query().Get("token"))
}
