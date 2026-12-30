package server_test

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/push"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/server"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/store"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

type fakeFriends struct {
	mu    sync.Mutex
	edges map[string][]string
}

func (f *fakeFriends) GetAcceptedFriendIDs(_ context.Context, userID string) ([]string, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	out := make([]string, len(f.edges[userID]))
	copy(out, f.edges[userID])
	return out, nil
}

func (f *fakeFriends) AreFriends(_ context.Context, userA, userB string) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	for _, id := range f.edges[userA] {
		if id == userB {
			return true, nil
		}
	}
	return false, nil
}

func readUntilType(t *testing.T, readFn func() wsEnvelope, want string) wsEnvelope {
	t.Helper()
	deadline := time.Now().Add(3 * time.Second)
	for time.Now().Before(deadline) {
		env := readFn()
		if env.Type == want {
			return env
		}
	}
	t.Fatalf("did not receive ws event %q before timeout", want)
	return wsEnvelope{}
}

func TestWebSocketPresenceAndFriendChallenge(t *testing.T) {
	t.Parallel()

	auth := &tokenAuthSupabase{
		users: map[string]*supabase.User{
			"tok-a": {ID: "u1", Role: "authenticated"},
			"tok-b": {ID: "u2", Role: "authenticated"},
			"tok-c": {ID: "u3", Role: "authenticated"},
		},
	}
	store := &fakeStore{ratings: map[string]int{"u1": 1300, "u2": 1250, "u3": 1200}}
	friends := &fakeFriends{
		edges: map[string][]string{
			"u1": {"u2"},
			"u2": {"u1"},
		},
	}

	srv := server.NewServer(auth, server.Options{
		Logger:     slog.Default(),
		Matchmaker: matchmaker.New(),
		Rooms:      room.NewManager(nil),
		Store:      store,
		Friends:    friends,
	})
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	connA := dialWS(t, ts.URL, "tok-a")
	_ = readWS(t, connA) // queue.status

	connB := dialWS(t, ts.URL, "tok-b")
	_ = readWS(t, connB) // queue.status

	connC := dialWS(t, ts.URL, "tok-c")
	_ = readWS(t, connC) // queue.status

	// Friend A subscribes to presence and sees B online (not stranger C).
	sendWS(t, connA, "presence.subscribe", nil)
	snapEnv := readUntilType(t, func() wsEnvelope { return readWS(t, connA) }, "presence.snapshot")
	var snap struct {
		Statuses map[string]string `json:"statuses"`
	}
	if err := json.Unmarshal(snapEnv.Payload, &snap); err != nil {
		t.Fatalf("decode presence.snapshot: %v", err)
	}
	if snap.Statuses["u2"] != "online" {
		t.Fatalf("expected u2 online, got %+v", snap.Statuses)
	}
	if _, leaked := snap.Statuses["u3"]; leaked {
		t.Fatalf("stranger u3 leaked into presence snapshot: %+v", snap.Statuses)
	}

	// Stranger C cannot challenge A.
	sendWS(t, connC, "challenge.send", map[string]any{
		"target_user_id": "u1",
		"rows":           9,
		"cols":           6,
		"turn_seconds":   30,
	})
	errEnv := readUntilType(t, func() wsEnvelope { return readWS(t, connC) }, "error")
	var errPayload struct {
		Code string `json:"code"`
	}
	if err := json.Unmarshal(errEnv.Payload, &errPayload); err != nil {
		t.Fatalf("decode error payload: %v", err)
	}
	if errPayload.Code != "not_friends" {
		t.Fatalf("expected not_friends error, got %q", errPayload.Code)
	}

	// Friend A challenges Friend B -> B declines -> A receives challenge.declined.
	sendWS(t, connA, "challenge.send", map[string]any{
		"target_user_id": "u2",
		"rows":           6,
		"cols":           4,
		"turn_seconds":   15,
	})
	incoming := readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "challenge.incoming")
	var incPayload struct {
		ChallengeID string `json:"challenge_id"`
		FromUserID  string `json:"from_user_id"`
	}
	if err := json.Unmarshal(incoming.Payload, &incPayload); err != nil {
		t.Fatalf("decode challenge.incoming: %v", err)
	}
	if incPayload.FromUserID != "u1" || incPayload.ChallengeID == "" {
		t.Fatalf("unexpected incoming payload: %+v", incPayload)
	}

	sendWS(t, connB, "challenge.respond", map[string]any{
		"challenge_id": incPayload.ChallengeID,
		"accept":       false,
	})
	declined := readUntilType(t, func() wsEnvelope { return readWS(t, connA) }, "challenge.declined")
	var decPayload struct {
		Reason string `json:"reason"`
	}
	if err := json.Unmarshal(declined.Payload, &decPayload); err != nil {
		t.Fatalf("decode challenge.declined: %v", err)
	}
	if decPayload.Reason != "declined" {
		t.Fatalf("expected declined reason, got %q", decPayload.Reason)
	}

	// Friend A challenges again -> Friend B accepts -> strictly casual match created.
	sendWS(t, connA, "challenge.send", map[string]any{
		"target_user_id": "u2",
		"rows":           6,
		"cols":           4,
		"turn_seconds":   30,
	})
	incoming2 := readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "challenge.incoming")
	var incPayload2 struct {
		ChallengeID string `json:"challenge_id"`
	}
	if err := json.Unmarshal(incoming2.Payload, &incPayload2); err != nil {
		t.Fatalf("decode challenge.incoming 2: %v", err)
	}

	sendWS(t, connB, "challenge.respond", map[string]any{
		"challenge_id": incPayload2.ChallengeID,
		"accept":       true,
	})
	foundA := readUntilType(t, func() wsEnvelope { return readWS(t, connA) }, "match.found")
	foundB := readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "match.found")

	var matchPayload struct {
		Snapshot room.Snapshot `json:"snapshot"`
	}
	if err := json.Unmarshal(foundA.Payload, &matchPayload); err != nil {
		t.Fatalf("decode match.found A: %v", err)
	}
	if matchPayload.Snapshot.Mode != "casual" {
		t.Fatalf("expected strictly casual friend duel, got %q", matchPayload.Snapshot.Mode)
	}
	if matchPayload.Snapshot.State.Rows != 6 || matchPayload.Snapshot.State.Cols != 4 {
		t.Fatalf("unexpected board dims: %dx%d", matchPayload.Snapshot.State.Rows, matchPayload.Snapshot.State.Cols)
	}
	if len(foundB.Payload) == 0 {
		t.Fatal("expected match.found payload for B")
	}

	// Valid emote relays to both players; rapid repeat is silently throttled.
	sendWS(t, connA, "match.emote", map[string]any{
		"match_id": matchPayload.Snapshot.MatchID,
		"emote_id": "boom",
	})
	emoteB := readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "match.emote")
	var emotePayload struct {
		UserID  string `json:"user_id"`
		EmoteID string `json:"emote_id"`
	}
	if err := json.Unmarshal(emoteB.Payload, &emotePayload); err != nil {
		t.Fatalf("decode match.emote: %v", err)
	}
	if emotePayload.UserID != "u1" || emotePayload.EmoteID != "boom" {
		t.Fatalf("unexpected emote payload: %+v", emotePayload)
	}

	// Invalid emote ID is rejected.
	sendWS(t, connA, "match.emote", map[string]any{
		"match_id": matchPayload.Snapshot.MatchID,
		"emote_id": "free_text_spam",
	})
	badEmote := readUntilType(t, func() wsEnvelope { return readWS(t, connA) }, "error")
	var badPayload struct {
		Code string `json:"code"`
	}
	if err := json.Unmarshal(badEmote.Payload, &badPayload); err != nil {
		t.Fatalf("decode bad emote error: %v", err)
	}
	if badPayload.Code != "invalid_emote" {
		t.Fatalf("expected invalid_emote, got %q", badPayload.Code)
	}
}

type recordingPushSender struct {
	mu   sync.Mutex
	sent []push.Message
}

func (r *recordingPushSender) SendToToken(_ context.Context, _ string, msg push.Message) (bool, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.sent = append(r.sent, msg)
	return false, nil
}

type staticPushStore struct {
	targets map[string]store.PushTargets
}

func (s *staticPushStore) GetPushTargets(_ context.Context, userID string) (store.PushTargets, error) {
	return s.targets[userID], nil
}

func (s *staticPushStore) GetUsername(_ context.Context, _ string) (string, error) {
	return "Alice", nil
}

func (s *staticPushStore) DeleteDeviceToken(_ context.Context, _ string) error {
	return nil
}

func TestOfflineFriendChallengeTriggersPushAndReplay(t *testing.T) {
	t.Parallel()

	auth := &tokenAuthSupabase{
		users: map[string]*supabase.User{
			"tok-a": {ID: "u1", Role: "authenticated"},
			"tok-b": {ID: "u2", Role: "authenticated"},
		},
	}
	matchStore := &fakeStore{ratings: map[string]int{"u1": 1300, "u2": 1250}}
	friends := &fakeFriends{
		edges: map[string][]string{
			"u1": {"u2"},
			"u2": {"u1"},
		},
	}
	pushSender := &recordingPushSender{}
	pushStore := &staticPushStore{
		targets: map[string]store.PushTargets{
			"u2": {
				Tokens:               []string{"fcm-tok-b"},
				NotifyFriendRequests: true,
				NotifyMatchInvites:   true,
			},
		},
	}

	srv := server.NewServer(auth, server.Options{
		Logger:     slog.Default(),
		Matchmaker: matchmaker.New(),
		Rooms:      room.NewManager(nil),
		Store:      matchStore,
		Friends:    friends,
		PushSender: pushSender,
		PushStore:  pushStore,
	})
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	// Only Friend A is online; Friend B is offline.
	connA := dialWS(t, ts.URL, "tok-a")
	_ = readWS(t, connA) // queue.status

	sendWS(t, connA, "challenge.send", map[string]any{
		"target_user_id": "u2",
		"rows":           6,
		"cols":           4,
		"turn_seconds":   30,
	})
	sentEnv := readUntilType(t, func() wsEnvelope { return readWS(t, connA) }, "challenge.sent")
	var sentPayload struct {
		ChallengeID string `json:"challenge_id"`
	}
	if err := json.Unmarshal(sentEnv.Payload, &sentPayload); err != nil {
		t.Fatalf("decode challenge.sent: %v", err)
	}
	if sentPayload.ChallengeID == "" {
		t.Fatal("expected non-empty challenge_id")
	}

	// Wait for async FCM push dispatch.
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		pushSender.mu.Lock()
		n := len(pushSender.sent)
		pushSender.mu.Unlock()
		if n == 1 {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	pushSender.mu.Lock()
	if len(pushSender.sent) != 1 || pushSender.sent[0].Data["type"] != "challenge_invite" {
		t.Fatalf("expected challenge_invite push, got %+v", pushSender.sent)
	}
	if pushSender.sent[0].Data["challenge_id"] != sentPayload.ChallengeID {
		t.Fatalf("push challenge_id mismatch: got %q want %q", pushSender.sent[0].Data["challenge_id"], sentPayload.ChallengeID)
	}
	pushSender.mu.Unlock()

	// When Friend B connects, the unexpired challenge is replayed immediately.
	connB := dialWS(t, ts.URL, "tok-b")
	incoming := readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "challenge.incoming")
	var incPayload struct {
		ChallengeID string `json:"challenge_id"`
	}
	if err := json.Unmarshal(incoming.Payload, &incPayload); err != nil {
		t.Fatalf("decode replayed challenge.incoming: %v", err)
	}
	if incPayload.ChallengeID != sentPayload.ChallengeID {
		t.Fatalf("replayed challenge_id mismatch: got %q want %q", incPayload.ChallengeID, sentPayload.ChallengeID)
	}
}

func TestAcceptingDuelLeavesRoomLobby(t *testing.T) {
	t.Parallel()

	auth := &tokenAuthSupabase{
		users: map[string]*supabase.User{
			"tok-a": {ID: "u1", Role: "authenticated"},
			"tok-b": {ID: "u2", Role: "authenticated"},
		},
	}
	matchStore := &fakeStore{ratings: map[string]int{"u1": 1300, "u2": 1250}}
	friends := &fakeFriends{
		edges: map[string][]string{
			"u1": {"u2"},
			"u2": {"u1"},
		},
	}

	srv := server.NewServer(auth, server.Options{
		Logger:     slog.Default(),
		Matchmaker: matchmaker.New(),
		Rooms:      room.NewManager(nil),
		Store:      matchStore,
		Friends:    friends,
	})
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	connA := dialWS(t, ts.URL, "tok-a")
	_ = readWS(t, connA)
	connB := dialWS(t, ts.URL, "tok-b")
	_ = readWS(t, connB)

	// Friend B creates a waiting room lobby before accepting A's duel.
	sendWS(t, connB, "room.create", map[string]any{
		"rows":         6,
		"cols":         4,
		"turn_seconds": 30,
	})
	_ = readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "room.updated")

	sendWS(t, connA, "challenge.send", map[string]any{
		"target_user_id": "u2",
		"rows":           6,
		"cols":           4,
		"turn_seconds":   30,
	})
	inc := readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "challenge.incoming")
	var incPayload struct {
		ChallengeID string `json:"challenge_id"`
	}
	if err := json.Unmarshal(inc.Payload, &incPayload); err != nil {
		t.Fatalf("decode challenge.incoming: %v", err)
	}

	sendWS(t, connB, "challenge.respond", map[string]any{
		"challenge_id": incPayload.ChallengeID,
		"accept":       true,
	})
	_ = readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "room.left")
	_ = readUntilType(t, func() wsEnvelope { return readWS(t, connB) }, "match.found")
}

type lastSeenRecordingStore struct {
	fakeStore
	mu      sync.Mutex
	updates []struct {
		userID string
		at     time.Time
	}
}

func (l *lastSeenRecordingStore) UpdateLastSeen(_ context.Context, userID string, at time.Time) error {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.updates = append(l.updates, struct {
		userID string
		at     time.Time
	}{userID: userID, at: at})
	return nil
}

func TestDisconnectRecordsLastSeenAndBroadcastsMS(t *testing.T) {
	t.Parallel()

	auth := &tokenAuthSupabase{
		users: map[string]*supabase.User{
			"tok-a": {ID: "u1", Role: "authenticated"},
			"tok-b": {ID: "u2", Role: "authenticated"},
		},
	}
	lsStore := &lastSeenRecordingStore{
		fakeStore: fakeStore{ratings: map[string]int{"u1": 1200, "u2": 1200}},
	}
	friends := &fakeFriends{
		edges: map[string][]string{
			"u1": {"u2"},
			"u2": {"u1"},
		},
	}

	srv := server.NewServer(auth, server.Options{
		Logger:     slog.Default(),
		Matchmaker: matchmaker.New(),
		Rooms:      room.NewManager(nil),
		Store:      lsStore,
		Friends:    friends,
	})
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	connA := dialWS(t, ts.URL, "tok-a")
	_ = readWS(t, connA)
	connB := dialWS(t, ts.URL, "tok-b")
	_ = readWS(t, connB)

	sendWS(t, connA, "presence.subscribe", nil)
	_ = readUntilType(t, func() wsEnvelope { return readWS(t, connA) }, "presence.snapshot")

	// Closing B broadcasts offline with last_seen_ms and persists last_seen_at.
	_ = connB.CloseNow()
	upd := readUntilType(t, func() wsEnvelope { return readWS(t, connA) }, "presence.update")
	var updPayload struct {
		UserID     string `json:"user_id"`
		Status     string `json:"status"`
		LastSeenMS int64  `json:"last_seen_ms"`
	}
	if err := json.Unmarshal(upd.Payload, &updPayload); err != nil {
		t.Fatalf("decode presence.update: %v", err)
	}
	if updPayload.UserID != "u2" || updPayload.Status != "offline" || updPayload.LastSeenMS <= 0 {
		t.Fatalf("unexpected offline update payload: %+v", updPayload)
	}

	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		lsStore.mu.Lock()
		n := len(lsStore.updates)
		lsStore.mu.Unlock()
		if n == 1 {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	lsStore.mu.Lock()
	defer lsStore.mu.Unlock()
	if len(lsStore.updates) != 1 || lsStore.updates[0].userID != "u2" {
		t.Fatalf("expected 1 last_seen update for u2, got %+v", lsStore.updates)
	}

	// Rapid reconnect + disconnect within the 30s throttle does not double-write.
	connB2 := dialWS(t, ts.URL, "tok-b")
	_ = readWS(t, connB2)
	_ = connB2.CloseNow()
	time.Sleep(50 * time.Millisecond)
	if len(lsStore.updates) != 1 {
		t.Fatalf("expected throttle to suppress duplicate write, got %d updates", len(lsStore.updates))
	}
}
