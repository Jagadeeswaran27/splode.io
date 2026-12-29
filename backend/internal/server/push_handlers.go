package server

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"fmt"
	"net/http"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/push"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/store"
)

// PushStore provides notification preferences, tokens, and stale-token cleanup.
type PushStore interface {
	GetPushTargets(ctx context.Context, userID string) (store.PushTargets, error)
	GetUsername(ctx context.Context, userID string) (string, error)
	DeleteDeviceToken(ctx context.Context, token string) error
}

type supabaseWebhookPayload struct {
	Type      string `json:"type"`
	Table     string `json:"table"`
	Record    struct {
		RequesterID string `json:"requester_id"`
		AddresseeID string `json:"addressee_id"`
		Status      string `json:"status"`
	} `json:"record"`
	OldRecord struct {
		Status string `json:"status"`
	} `json:"old_record"`
}

func (s *Server) handleSocialPushWebhook(w http.ResponseWriter, r *http.Request) {
	if s.pushWebhookSecret == "" {
		s.writeJSON(w, http.StatusServiceUnavailable, errorResponse{
			Error: "push webhook not configured",
		})
		return
	}

	got := r.Header.Get("X-Webhook-Secret")
	if subtle.ConstantTimeCompare([]byte(got), []byte(s.pushWebhookSecret)) != 1 {
		s.writeJSON(w, http.StatusUnauthorized, errorResponse{Error: "unauthorized"})
		return
	}

	var payload supabaseWebhookPayload
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<16)).Decode(&payload); err != nil {
		s.writeJSON(w, http.StatusBadRequest, errorResponse{Error: "invalid payload"})
		return
	}

	if payload.Table != "friendships" {
		s.writeJSON(w, http.StatusOK, map[string]string{"status": "ignored"})
		return
	}

	switch payload.Type {
	case "INSERT":
		if payload.Record.Status == "pending" &&
			payload.Record.AddresseeID != "" &&
			payload.Record.RequesterID != "" {
			s.dispatchFriendPushAsync(
				payload.Record.AddresseeID,
				payload.Record.RequesterID,
				"friend_request",
				"New Friend Request",
				"%s sent you a friend request",
			)
		}
	case "UPDATE":
		if payload.OldRecord.Status == "pending" &&
			payload.Record.Status == "accepted" &&
			payload.Record.AddresseeID != "" &&
			payload.Record.RequesterID != "" {
			s.dispatchFriendPushAsync(
				payload.Record.RequesterID,
				payload.Record.AddresseeID,
				"friend_accept",
				"Friend Request Accepted",
				"%s accepted your friend request",
			)
		}
	}

	s.writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (s *Server) dispatchFriendPushAsync(
	targetUserID, actorUserID, notifType, title, bodyFormat string,
) {
	if s.pushSender == nil || s.pushStore == nil {
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()

		actorName, err := s.pushStore.GetUsername(ctx, actorUserID)
		if err != nil {
			s.logger.Warn("push failed to load actor username", "actor_id", actorUserID, "err", err)
			actorName = "A player"
		}
		s.sendPushToUser(ctx, targetUserID, notifType, push.Message{
			Title: title,
			Body:  fmt.Sprintf(bodyFormat, actorName),
			Data: map[string]string{
				"type":          notifType,
				"actor_user_id": actorUserID,
			},
		})
	}()
}

func (s *Server) dispatchChallengePushAsync(ch *pendingChallenge) {
	if s.pushSender == nil || s.pushStore == nil || ch == nil {
		return
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()

		s.sendPushToUser(ctx, ch.TargetUserID, "challenge_invite", push.Message{
			Title: "Match Invite",
			Body:  fmt.Sprintf("%s invited you to a %d×%d duel", ch.FromUsername, ch.Rows, ch.Cols),
			Data: map[string]string{
				"type":          "challenge_invite",
				"challenge_id":  ch.ID,
				"from_user_id":  ch.FromUserID,
				"from_username": ch.FromUsername,
			},
		})
	}()
}

func (s *Server) sendPushToUser(ctx context.Context, userID, notifType string, msg push.Message) {
	targets, err := s.pushStore.GetPushTargets(ctx, userID)
	if err != nil {
		s.logger.Warn("push failed to fetch targets", "user_id", userID, "type", notifType, "err", err)
		return
	}

	switch notifType {
	case "friend_request", "friend_accept":
		if !targets.NotifyFriendRequests {
			return
		}
	case "challenge_invite":
		if !targets.NotifyMatchInvites {
			return
		}
	}

	for _, token := range targets.Tokens {
		unregistered, err := s.pushSender.SendToToken(ctx, token, msg)
		if unregistered {
			if delErr := s.pushStore.DeleteDeviceToken(ctx, token); delErr != nil {
				s.logger.Warn("push failed to delete stale token", "user_id", userID, "err", delErr)
			}
			continue
		}
		if err != nil {
			s.logger.Warn("push send failed", "user_id", userID, "type", notifType, "err", err)
		}
	}
}
