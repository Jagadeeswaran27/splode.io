package store

import (
	"context"
	"fmt"
	"net/url"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

// PushTargets holds a recipient's active device tokens and notification preferences.
type PushTargets struct {
	Tokens               []string
	NotifyFriendRequests bool
	NotifyMatchInvites   bool
}

// PushStore reads FCM tokens/preferences and prunes invalid tokens via Supabase.
type PushStore struct {
	client *supabase.Client
}

// NewPushStore creates a Supabase-backed push token & preference store.
func NewPushStore(client *supabase.Client) *PushStore {
	return &PushStore{client: client}
}

// GetPushTargets fetches a user's notification preferences and registered device tokens.
func (s *PushStore) GetPushTargets(ctx context.Context, userID string) (PushTargets, error) {
	var profiles []struct {
		NotifyFriendRequests bool `json:"notify_friend_requests"`
		NotifyMatchInvites   bool `json:"notify_match_invites"`
	}
	if err := s.client.RestGet(ctx, supabase.RestGetRequest{
		Table: "profiles",
		Query: url.Values{
			"select": {"notify_friend_requests,notify_match_invites"},
			"id":     {"eq." + userID},
			"limit":  {"1"},
		},
	}, &profiles); err != nil {
		return PushTargets{}, fmt.Errorf("push_store: fetch profile prefs: %w", err)
	}

	targets := PushTargets{
		NotifyFriendRequests: true,
		NotifyMatchInvites:   true,
	}
	if len(profiles) > 0 {
		targets.NotifyFriendRequests = profiles[0].NotifyFriendRequests
		targets.NotifyMatchInvites = profiles[0].NotifyMatchInvites
	}

	var rows []struct {
		Token string `json:"token"`
	}
	if err := s.client.RestGet(ctx, supabase.RestGetRequest{
		Table: "device_tokens",
		Query: url.Values{
			"select":  {"token"},
			"user_id": {"eq." + userID},
		},
	}, &rows); err != nil {
		return PushTargets{}, fmt.Errorf("push_store: fetch device tokens: %w", err)
	}

	tokens := make([]string, 0, len(rows))
	for _, r := range rows {
		if r.Token != "" {
			tokens = append(tokens, r.Token)
		}
	}
	targets.Tokens = tokens
	return targets, nil
}

// GetUsername fetches a player's display name for notification copy.
func (s *PushStore) GetUsername(ctx context.Context, userID string) (string, error) {
	profile, err := s.client.GetProfile(ctx, userID)
	if err != nil {
		return "", fmt.Errorf("push_store: fetch username: %w", err)
	}
	if profile.Username == "" {
		return "A player", nil
	}
	return profile.Username, nil
}

// DeleteDeviceToken removes a permanently invalid FCM token from Postgres.
func (s *PushStore) DeleteDeviceToken(ctx context.Context, token string) error {
	return s.client.RestDelete(ctx, "device_tokens", url.Values{
		"token": {"eq." + token},
	})
}
