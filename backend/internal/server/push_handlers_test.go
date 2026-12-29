package server

import (
	"bytes"
	"context"
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/push"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/store"
)

type fakePushSender struct {
	mu   sync.Mutex
	sent []struct {
		token string
		msg   push.Message
	}
	deadTok string
}

func (f *fakePushSender) SendToToken(_ context.Context, token string, msg push.Message) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if token == f.deadTok {
		return true, context.DeadlineExceeded
	}
	f.sent = append(f.sent, struct {
		token string
		msg   push.Message
	}{token: token, msg: msg})
	return false, nil
}

type fakePushStore struct {
	mu      sync.Mutex
	targets map[string]store.PushTargets
	names   map[string]string
	deleted []string
}

func (f *fakePushStore) GetPushTargets(_ context.Context, userID string) (store.PushTargets, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.targets[userID], nil
}

func (f *fakePushStore) GetUsername(_ context.Context, userID string) (string, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if name, ok := f.names[userID]; ok {
		return name, nil
	}
	return "Player", nil
}

func (f *fakePushStore) DeleteDeviceToken(_ context.Context, token string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.deleted = append(f.deleted, token)
	return nil
}

func TestSocialPushWebhookAuthAndDispatch(t *testing.T) {
	sender := &fakePushSender{deadTok: "stale-tok"}
	ps := &fakePushStore{
		targets: map[string]store.PushTargets{
			"u2": {
				Tokens:               []string{"good-tok", "stale-tok"},
				NotifyFriendRequests: true,
				NotifyMatchInvites:   true,
			},
		},
		names: map[string]string{"u1": "Maya"},
	}

	srv := NewServer(nil, Options{
		PushSender:        sender,
		PushStore:         ps,
		PushWebhookSecret: "top-secret",
	})

	body := `{"type":"INSERT","table":"friendships","record":{"requester_id":"u1","addressee_id":"u2","status":"pending"}}`

	// Rejects missing secret.
	req := httptest.NewRequest(http.MethodPost, "/internal/push/social", bytes.NewBufferString(body))
	rec := httptest.NewRecorder()
	srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401, got %d", rec.Code)
	}

	// Accepts valid secret and prunes stale token.
	req = httptest.NewRequest(http.MethodPost, "/internal/push/social", bytes.NewBufferString(body))
	req.Header.Set("X-Webhook-Secret", "top-secret")
	rec = httptest.NewRecorder()
	srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d", rec.Code)
	}

	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		sender.mu.Lock()
		nSent := len(sender.sent)
		sender.mu.Unlock()
		ps.mu.Lock()
		nDel := len(ps.deleted)
		ps.mu.Unlock()
		if nSent == 1 && nDel == 1 {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}

	sender.mu.Lock()
	defer sender.mu.Unlock()
	if len(sender.sent) != 1 || sender.sent[0].msg.Data["type"] != "friend_request" {
		t.Fatalf("unexpected sent pushes: %+v", sender.sent)
	}
	if sender.sent[0].msg.Body != "Maya sent you a friend request" {
		t.Fatalf("unexpected push body: %q", sender.sent[0].msg.Body)
	}

	ps.mu.Lock()
	defer ps.mu.Unlock()
	if len(ps.deleted) != 1 || ps.deleted[0] != "stale-tok" {
		t.Fatalf("expected stale token deletion, got %+v", ps.deleted)
	}
}
