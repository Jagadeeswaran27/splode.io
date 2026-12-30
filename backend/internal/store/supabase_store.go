package store

import (
	"context"
	"fmt"
	"net/url"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

// SupabaseStore persists multiplayer match milestones to Supabase Postgres.
type SupabaseStore struct {
	client *supabase.Client
}

// NewSupabaseStore returns a new Supabase-backed match store.
func NewSupabaseStore(client *supabase.Client) *SupabaseStore {
	return &SupabaseStore{client: client}
}

// GetProfileRating returns the player's authoritative blast_points from public.profiles.
func (s *SupabaseStore) GetProfileRating(ctx context.Context, userID string) (int, error) {
	_, bp, err := s.GetProfileSummary(ctx, userID)
	return bp, err
}

// GetProfileSummary returns the player's display username and authoritative blast_points.
func (s *SupabaseStore) GetProfileSummary(ctx context.Context, userID string) (string, int, error) {
	profile, err := s.client.GetProfile(ctx, userID)
	if err != nil {
		return "", 0, fmt.Errorf("store: fetch profile: %w", err)
	}
	username := profile.Username
	if username == "" {
		username = "Player"
	}
	return username, profile.BlastPoints, nil
}

// CreateMatch inserts the initial matches and match_players rows in Postgres.
func (s *SupabaseStore) CreateMatch(ctx context.Context, cfg room.Config) error {
	matchRow := map[string]any{
		"id":           cfg.MatchID,
		"mode":         cfg.Mode,
		"rows":         cfg.Rows,
		"cols":         cfg.Cols,
		"turn_seconds": cfg.TurnSeconds,
		"status":       "in_progress",
	}
	if cfg.RoomCode != "" {
		matchRow["room_code"] = cfg.RoomCode
	}
	if cfg.HostID != "" {
		matchRow["host_id"] = cfg.HostID
	}
	if err := s.client.RestPost(ctx, supabase.RestPostRequest{
		Table: "matches",
		Body:  matchRow,
	}, nil); err != nil {
		return fmt.Errorf("store: insert match: %w", err)
	}

	playerRows := make([]map[string]any, len(cfg.Players))
	for i, p := range cfg.Players {
		playerRows[i] = map[string]any{
			"match_id":      cfg.MatchID,
			"user_id":       p.UserID,
			"seat_index":    p.SeatIndex,
			"color":         p.Color,
			"rating_before": p.Rating,
		}
	}
	if err := s.client.RestPost(ctx, supabase.RestPostRequest{
		Table: "match_players",
		Body:  playerRows,
	}, nil); err != nil {
		return fmt.Errorf("store: insert match players: %w", err)
	}
	return nil
}

// RecordMatchResult atomically persists match completion, moves, and BP deltas via RPC.
func (s *SupabaseStore) RecordMatchResult(ctx context.Context, res room.Result) error {
	seatByUser := make(map[string]int, len(res.Players))
	players := make([]map[string]any, len(res.Players))
	for i, p := range res.Players {
		seatByUser[p.UserID] = i
		players[i] = map[string]any{
			"user_id":      p.UserID,
			"rating_delta": p.RatingDelta,
			"result":       p.Result,
		}
	}

	// Encode moves as compact [seat_index, row, col] tuples for `public.match_replays`.
	moves := make([][3]int, 0, len(res.Moves))
	for _, m := range res.Moves {
		if seat, ok := seatByUser[m.UserID]; ok {
			moves = append(moves, [3]int{seat, m.Row, m.Col})
		}
	}

	eliminations := make([]map[string]any, len(res.Eliminations))
	for i, e := range res.Eliminations {
		eliminations[i] = map[string]any{
			"user_id":    e.UserID,
			"after_turn": e.AfterTurn,
			"reason":     e.Reason,
			"at":         e.At,
		}
	}

	var winner any
	if res.WinnerID != "" {
		winner = res.WinnerID
	}

	params := map[string]any{
		"p_match_id":     res.MatchID,
		"p_winner_id":    winner,
		"p_end_reason":   res.EndReason,
		"p_turn_count":   res.TurnCount,
		"p_players":      players,
		"p_moves":        moves,
		"p_eliminations": eliminations,
	}
	if err := s.client.CallRPC(ctx, "record_match_result", params, nil); err != nil {
		return fmt.Errorf("store: record_match_result rpc: %w", err)
	}
	return nil
}

type friendshipPairRow struct {
	RequesterID string `json:"requester_id"`
	AddresseeID string `json:"addressee_id"`
}

// GetAcceptedFriendIDs returns all accepted friend user IDs for userID.
func (s *SupabaseStore) GetAcceptedFriendIDs(ctx context.Context, userID string) ([]string, error) {
	var rows []friendshipPairRow
	err := s.client.RestGet(
		ctx,
		supabase.RestGetRequest{
			Table: "friendships",
			Query: url.Values{
				"select": []string{"requester_id,addressee_id"},
				"status": []string{"eq.accepted"},
				"or":     []string{fmt.Sprintf("(requester_id.eq.%s,addressee_id.eq.%s)", userID, userID)},
			},
		},
		&rows,
	)
	if err != nil {
		return nil, fmt.Errorf("store: fetch accepted friends: %w", err)
	}

	ids := make([]string, 0, len(rows))
	for _, row := range rows {
		if row.RequesterID == userID {
			ids = append(ids, row.AddresseeID)
		} else {
			ids = append(ids, row.RequesterID)
		}
	}
	return ids, nil
}

// AreFriends reports whether userA and userB have an accepted friendship.
func (s *SupabaseStore) AreFriends(ctx context.Context, userA, userB string) (bool, error) {
	ids, err := s.GetAcceptedFriendIDs(ctx, userA)
	if err != nil {
		return false, err
	}
	for _, id := range ids {
		if id == userB {
			return true, nil
		}
	}
	return false, nil
}

// UpdateLastSeen records when userID was last connected over WebSocket.
func (s *SupabaseStore) UpdateLastSeen(ctx context.Context, userID string, at time.Time) error {
	return s.client.RestPatch(
		ctx,
		"profiles",
		url.Values{"id": {"eq." + userID}},
		map[string]any{"last_seen_at": at.UTC().Format(time.RFC3339Nano)},
	)
}
