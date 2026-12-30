package server

import (
	"context"
	"encoding/json"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
)

const (
	challengeTTL          = 60 * time.Second
	challengeStartDelay   = 2 * time.Second
	lastSeenWriteThrottle = 30 * time.Second
	presenceStatusOffline = "offline"
	presenceStatusOnline  = "online"
	presenceStatusInMatch = "in_match"
)

type lastSeenWriter interface {
	UpdateLastSeen(ctx context.Context, userID string, at time.Time) error
}

// FriendStore provides accepted friendship lookups for presence and direct challenges.
type FriendStore interface {
	GetAcceptedFriendIDs(ctx context.Context, userID string) ([]string, error)
	AreFriends(ctx context.Context, userA, userB string) (bool, error)
}

type pendingChallenge struct {
	ID           string
	FromUserID   string
	FromUsername string
	FromRating   int
	TargetUserID string
	Rows         int
	Cols         int
	TurnSeconds  int
	ExpiresAt    time.Time
}

type wsChallengeSendPayload struct {
	TargetUserID string `json:"target_user_id"`
	Rows         int    `json:"rows"`
	Cols         int    `json:"cols"`
	TurnSeconds  int    `json:"turn_seconds"`
}

type wsChallengeRespondPayload struct {
	ChallengeID string `json:"challenge_id"`
	Accept      bool   `json:"accept"`
}

type wsChallengeCancelPayload struct {
	ChallengeID string `json:"challenge_id"`
}

func (s *Server) presenceStatusOf(userID string) string {
	if _, inMatch := s.rooms.GetByUser(userID); inMatch {
		return presenceStatusInMatch
	}
	s.wsMu.Lock()
	_, online := s.wsClients[userID]
	s.wsMu.Unlock()
	if online {
		return presenceStatusOnline
	}
	return presenceStatusOffline
}

func (s *Server) handleWSPresenceSubscribe(ctx context.Context, client *wsConn) {
	if s.friends == nil {
		_ = client.send(ctx, "presence.snapshot", map[string]any{
			"statuses": map[string]string{},
		})
		return
	}

	friendIDs, err := s.friends.GetAcceptedFriendIDs(ctx, client.userID)
	if err != nil {
		s.logger.WarnContext(ctx, "ws failed to load friends for presence", "user_id", client.userID, "err", err)
		_ = client.send(ctx, "presence.snapshot", map[string]any{
			"statuses": map[string]string{},
		})
		return
	}

	statuses := make(map[string]string)
	for _, id := range friendIDs {
		status := s.presenceStatusOf(id)
		if status != presenceStatusOffline {
			statuses[id] = status
		}
	}
	_ = client.send(ctx, "presence.snapshot", map[string]any{
		"statuses": statuses,
	})
}

func (s *Server) notifyFriendsPresence(ctx context.Context, userID, status string) {
	if s.friends == nil {
		return
	}
	friendIDs, err := s.friends.GetAcceptedFriendIDs(ctx, userID)
	if err != nil {
		s.logger.WarnContext(ctx, "ws failed to notify friends presence", "user_id", userID, "err", err)
		return
	}
	if len(friendIDs) == 0 {
		return
	}
	payload := map[string]any{
		"user_id": userID,
		"status":  status,
	}
	if status == presenceStatusOffline {
		payload["last_seen_ms"] = time.Now().UnixMilli()
	}
	s.broadcast(ctx, friendIDs, "presence.update", payload)
}

func (s *Server) recordLastSeenAsync(userID string, at time.Time) {
	writer, ok := s.store.(lastSeenWriter)
	if !ok || userID == "" {
		return
	}

	s.lastSeenMu.Lock()
	if prev, exists := s.lastSeenSavedAt[userID]; exists && at.Sub(prev) < lastSeenWriteThrottle {
		s.lastSeenMu.Unlock()
		return
	}
	s.lastSeenSavedAt[userID] = at
	s.lastSeenMu.Unlock()

	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		if err := writer.UpdateLastSeen(ctx, userID, at); err != nil {
			s.logger.Warn("failed to persist last_seen_at", "user_id", userID, "err", err)
		}
	}()
}

func (s *Server) notifyPlayersPresence(playerIDs []string, statusOverride string) {
	ctx := context.Background()
	for _, id := range playerIDs {
		status := statusOverride
		if status == "" {
			status = s.presenceStatusOf(id)
		}
		s.notifyFriendsPresence(ctx, id, status)
	}
}

func (s *Server) loadProfileOrDefault(ctx context.Context, userID string) (string, int) {
	username := "Player"
	rating := 1200
	if s.store == nil {
		return username, rating
	}
	if summaryStore, ok := s.store.(interface {
		GetProfileSummary(ctx context.Context, userID string) (string, int, error)
	}); ok {
		if name, bp, err := summaryStore.GetProfileSummary(ctx, userID); err == nil {
			if name != "" {
				username = name
			}
			rating = bp
		}
		return username, rating
	}
	if bp, err := s.store.GetProfileRating(ctx, userID); err == nil {
		rating = bp
	}
	return username, rating
}

func (s *Server) handleWSChallengeSend(ctx context.Context, client *wsConn, userID string, raw json.RawMessage) {
	var req wsChallengeSendPayload
	if len(raw) > 0 {
		if err := json.Unmarshal(raw, &req); err != nil {
			_ = client.send(ctx, "error", map[string]string{
				"code":    "bad_payload",
				"message": "invalid challenge.send payload",
			})
			return
		}
	}

	if req.TargetUserID == "" || req.TargetUserID == userID {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "invalid_target",
			"message": "invalid challenge target",
		})
		return
	}

	// Direct friend duels are strictly casual / unranked.
	pool, err := normalizePool(queueJoinRequest{
		Mode:        "casual",
		Rows:        req.Rows,
		Cols:        req.Cols,
		TurnSeconds: req.TurnSeconds,
	})
	if err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "invalid_pool",
			"message": err.Error(),
		})
		return
	}

	if s.friends == nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "social_unavailable",
			"message": "friend challenges are unavailable",
		})
		return
	}

	areFriends, err := s.friends.AreFriends(ctx, userID, req.TargetUserID)
	if err != nil {
		s.logger.ErrorContext(ctx, "challenge friendship check failed", "user_id", userID, "target_id", req.TargetUserID, "err", err)
		_ = client.send(ctx, "error", map[string]string{
			"code":    "social_error",
			"message": "failed to verify friendship",
		})
		return
	}
	if !areFriends {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "not_friends",
			"message": "you can only challenge accepted friends",
		})
		return
	}

	if _, inMatch := s.rooms.GetByUser(userID); inMatch {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "already_in_match",
			"message": "finish your current match first",
		})
		return
	}
	if _, inMatch := s.rooms.GetByUser(req.TargetUserID); inMatch {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "target_busy",
			"message": "your friend is currently in a match",
		})
		return
	}

	if !s.isWSOnline(req.TargetUserID) && s.pushSender == nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "target_offline",
			"message": "your friend is offline",
		})
		return
	}

	challengeID, err := newUUID()
	if err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "internal_error",
			"message": "failed to create challenge",
		})
		return
	}

	fromName, fromRating := s.loadProfileOrDefault(ctx, userID)
	ch := &pendingChallenge{
		ID:           challengeID,
		FromUserID:   userID,
		FromUsername: fromName,
		FromRating:   fromRating,
		TargetUserID: req.TargetUserID,
		Rows:         pool.Rows,
		Cols:         pool.Cols,
		TurnSeconds:  pool.TurnSeconds,
		ExpiresAt:    time.Now().Add(challengeTTL),
	}

	// Replace any existing outgoing challenge from this sender.
	var replaced *pendingChallenge
	s.challengeMu.Lock()
	for id, existing := range s.challenges {
		if existing.FromUserID == userID {
			replaced = existing
			delete(s.challenges, id)
			break
		}
	}
	s.challenges[ch.ID] = ch
	s.challengeMu.Unlock()

	if replaced != nil {
		s.broadcast(ctx, []string{replaced.TargetUserID}, "challenge.declined", map[string]any{
			"challenge_id": replaced.ID,
			"by_user_id":   userID,
			"reason":       "cancelled",
		})
	}

	_ = client.send(ctx, "challenge.sent", map[string]any{
		"challenge_id":   ch.ID,
		"target_user_id": ch.TargetUserID,
		"rows":           ch.Rows,
		"cols":           ch.Cols,
		"turn_seconds":   ch.TurnSeconds,
		"expires_at_ms":  ch.ExpiresAt.UnixMilli(),
	})
	s.broadcast(ctx, []string{ch.TargetUserID}, "challenge.incoming", map[string]any{
		"challenge_id":  ch.ID,
		"from_user_id":  ch.FromUserID,
		"from_username": ch.FromUsername,
		"from_rating":   ch.FromRating,
		"rows":          ch.Rows,
		"cols":          ch.Cols,
		"turn_seconds":  ch.TurnSeconds,
		"expires_at_ms": ch.ExpiresAt.UnixMilli(),
	})

	if !s.isWSOnline(ch.TargetUserID) {
		s.dispatchChallengePushAsync(ch)
	}
}

func (s *Server) isWSOnline(userID string) bool {
	s.wsMu.Lock()
	_, online := s.wsClients[userID]
	s.wsMu.Unlock()
	return online
}

func (s *Server) replayPendingChallenge(ctx context.Context, client *wsConn) {
	now := time.Now()
	var match *pendingChallenge

	s.challengeMu.Lock()
	for id, existing := range s.challenges {
		if now.After(existing.ExpiresAt) {
			delete(s.challenges, id)
			continue
		}
		if existing.TargetUserID == client.userID {
			match = existing
		}
	}
	s.challengeMu.Unlock()

	if match != nil {
		_ = client.send(ctx, "challenge.incoming", map[string]any{
			"challenge_id":  match.ID,
			"from_user_id":  match.FromUserID,
			"from_username": match.FromUsername,
			"from_rating":   match.FromRating,
			"rows":          match.Rows,
			"cols":          match.Cols,
			"turn_seconds":  match.TurnSeconds,
			"expires_at_ms": match.ExpiresAt.UnixMilli(),
		})
	}
}

func (s *Server) handleWSChallengeRespond(ctx context.Context, client *wsConn, userID string, raw json.RawMessage) {
	var req wsChallengeRespondPayload
	if err := json.Unmarshal(raw, &req); err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "bad_payload",
			"message": "invalid challenge.respond payload",
		})
		return
	}

	s.challengeMu.Lock()
	ch, exists := s.challenges[req.ChallengeID]
	if !exists || ch.TargetUserID != userID {
		s.challengeMu.Unlock()
		_ = client.send(ctx, "error", map[string]string{
			"code":    "challenge_not_found",
			"message": "challenge expired or not found",
		})
		return
	}
	delete(s.challenges, req.ChallengeID)
	s.challengeMu.Unlock()

	if !req.Accept {
		s.broadcast(ctx, []string{ch.FromUserID}, "challenge.declined", map[string]any{
			"challenge_id": ch.ID,
			"by_user_id":   userID,
			"reason":       "declined",
		})
		return
	}

	if _, inMatch := s.rooms.GetByUser(ch.FromUserID); inMatch {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "opponent_busy",
			"message": "challenger is already in a match",
		})
		return
	}
	if _, inMatch := s.rooms.GetByUser(userID); inMatch {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "already_in_match",
			"message": "finish your current match first",
		})
		return
	}

	// Remove both players from random matchmaking queues and room lobbies before creating the duel.
	s.matchmaker.Cancel(ch.FromUserID)
	s.matchmaker.Cancel(userID)
	s.leaveLobbyIfJoined(ctx, ch.FromUserID)
	s.leaveLobbyIfJoined(ctx, userID)

	matchID, err := newUUID()
	if err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "internal_error",
			"message": "failed to start duel",
		})
		return
	}

	targetName, targetRating := s.loadProfileOrDefault(ctx, userID)
	playerA := room.Player{
		UserID:   ch.FromUserID,
		Username: ch.FromUsername,
		Rating:   ch.FromRating,
	}
	playerB := room.Player{
		UserID:   userID,
		Username: targetName,
		Rating:   targetRating,
	}
	if coinFlip() {
		playerA, playerB = playerB, playerA
	}
	playerA.SeatIndex, playerA.Color = 0, colorPlayerOne
	playerB.SeatIndex, playerB.Color = 1, colorPlayerTwo

	cfg := room.Config{
		MatchID:     matchID,
		Mode:        "casual", // Strictly unranked for direct friend duels.
		Rows:        ch.Rows,
		Cols:        ch.Cols,
		TurnSeconds: ch.TurnSeconds,
		StartDelay:  challengeStartDelay,
		Players:     []room.Player{playerA, playerB},
	}

	if s.store != nil {
		if err := s.store.CreateMatch(ctx, cfg); err != nil {
			s.logger.ErrorContext(ctx, "failed to persist friend duel", "match_id", matchID, "err", err)
			_ = client.send(ctx, "error", map[string]string{
				"code":    "match_create_failed",
				"message": "failed to start friend duel",
			})
			return
		}
	}

	r, err := s.rooms.Create(cfg)
	if err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "match_create_failed",
			"message": err.Error(),
		})
		return
	}

	if s.onMatchCreated != nil {
		s.onMatchCreated(r)
	}
}

func (s *Server) handleWSChallengeCancel(ctx context.Context, client *wsConn, userID string, raw json.RawMessage) {
	var req wsChallengeCancelPayload
	if err := json.Unmarshal(raw, &req); err != nil {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "bad_payload",
			"message": "invalid challenge.cancel payload",
		})
		return
	}

	s.challengeMu.Lock()
	ch, exists := s.challenges[req.ChallengeID]
	if !exists || ch.FromUserID != userID {
		s.challengeMu.Unlock()
		return
	}
	delete(s.challenges, req.ChallengeID)
	s.challengeMu.Unlock()

	s.broadcast(ctx, []string{ch.TargetUserID}, "challenge.declined", map[string]any{
		"challenge_id": ch.ID,
		"by_user_id":   userID,
		"reason":       "cancelled",
	})
}

func (s *Server) cancelUserChallenges(ctx context.Context, userID string) {
	var cancelled []*pendingChallenge
	s.challengeMu.Lock()
	for id, ch := range s.challenges {
		if ch.FromUserID == userID || ch.TargetUserID == userID {
			cancelled = append(cancelled, ch)
			delete(s.challenges, id)
		}
	}
	s.challengeMu.Unlock()

	for _, ch := range cancelled {
		other := ch.TargetUserID
		if other == userID {
			other = ch.FromUserID
		}
		s.broadcast(ctx, []string{other}, "challenge.declined", map[string]any{
			"challenge_id": ch.ID,
			"by_user_id":   userID,
			"reason":       "cancelled",
		})
	}
}

func (s *Server) sweepExpiredChallenges(ctx context.Context) {
	now := time.Now()
	var expired []*pendingChallenge
	s.challengeMu.Lock()
	for id, ch := range s.challenges {
		if !now.Before(ch.ExpiresAt) {
			expired = append(expired, ch)
			delete(s.challenges, id)
		}
	}
	s.challengeMu.Unlock()

	for _, ch := range expired {
		s.broadcast(ctx, []string{ch.FromUserID, ch.TargetUserID}, "challenge.declined", map[string]any{
			"challenge_id": ch.ID,
			"reason":       "expired",
		})
	}
}

const emoteCooldown = 1500 * time.Millisecond

var allowedEmotes = map[string]struct{}{
	"boom":       {},
	"sweat":      {},
	"mind_blown": {},
	"rip":        {},
	"popcorn":    {},
	"sus":        {},
	"crown":      {},
	"hurry":      {},
}

type wsEmotePayload struct {
	MatchID string `json:"match_id"`
	EmoteID string `json:"emote_id"`
}

func (s *Server) handleWSEmote(ctx context.Context, client *wsConn, userID string, raw json.RawMessage) {
	var req wsEmotePayload
	if err := json.Unmarshal(raw, &req); err != nil {
		return
	}
	if _, ok := allowedEmotes[req.EmoteID]; !ok {
		_ = client.send(ctx, "error", map[string]string{
			"code":    "invalid_emote",
			"message": "unsupported emote",
		})
		return
	}

	active, exists := s.rooms.Get(req.MatchID)
	if !exists {
		return
	}

	playerIDs := active.PlayerIDs()
	isParticipant := false
	for _, id := range playerIDs {
		if id == userID {
			isParticipant = true
			break
		}
	}
	if !isParticipant {
		return
	}

	now := time.Now()
	s.emoteMu.Lock()
	if last, ok := s.lastEmoteAt[userID]; ok && now.Sub(last) < emoteCooldown {
		s.emoteMu.Unlock()
		return
	}
	s.lastEmoteAt[userID] = now
	s.emoteMu.Unlock()

	s.broadcast(ctx, s.rooms.AudienceIDs(active), "match.emote", map[string]any{
		"match_id":   req.MatchID,
		"user_id":    userID,
		"emote_id":   req.EmoteID,
		"sent_at_ms": now.UnixMilli(),
	})
}

func (s *Server) clearEmoteRateLimit(userID string) {
	s.emoteMu.Lock()
	delete(s.lastEmoteAt, userID)
	s.emoteMu.Unlock()
}
