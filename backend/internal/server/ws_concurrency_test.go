package server_test

import (
	"context"
	"log/slog"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/server"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

func TestWebSocketSessionReplacementNoFalseDisconnect(t *testing.T) {
	t.Parallel()

	auth := &tokenAuthSupabase{
		users: map[string]*supabase.User{
			"tok-a": {ID: "u1", Role: "authenticated"},
			"tok-b": {ID: "u2", Role: "authenticated"},
		},
	}
	store := &fakeStore{
		ratings: map[string]int{"u1": 1200, "u2": 1200},
	}
	app := server.NewServer(auth, server.Options{
		Logger:     slog.New(slog.DiscardHandler),
		Matchmaker: matchmaker.New(),
		Rooms:      room.NewManager(store),
		Store:      store,
	})
	srv := httptest.NewServer(app.Handler())
	defer srv.Close()

	connA1 := dialWS(t, srv.URL, "tok-a")
	connB := dialWS(t, srv.URL, "tok-b")
	readWS(t, connA1) // initial queue.status
	readWS(t, connB)  // initial queue.status

	join := map[string]any{"mode": "ranked", "rows": 6, "cols": 4, "turn_seconds": 30}
	sendWS(t, connA1, "queue.join", join)
	readWS(t, connA1) // queued
	sendWS(t, connB, "queue.join", join)
	readWS(t, connB) // queued

	if env := readWS(t, connA1); env.Type != "match.found" {
		t.Fatalf("expected match.found for A1, got %s", env.Type)
	}
	if env := readWS(t, connB); env.Type != "match.found" {
		t.Fatalf("expected match.found for B, got %s", env.Type)
	}

	// Open a replacement socket for u1 while connA1 is still open.
	// Server must notify connA1 and replace it without emitting a false opponent_disconnected to u2.
	connA2 := dialWS(t, srv.URL, "tok-a")
	if env := readWS(t, connA2); env.Type != "match.state" {
		t.Fatalf("expected match.state on replacement socket, got %s", env.Type)
	}
	if env := readWS(t, connA1); env.Type != "session.replaced" {
		t.Fatalf("expected session.replaced on old socket, got %s", env.Type)
	}

	checkCtx, cancel := context.WithTimeout(context.Background(), 400*time.Millisecond)
	defer cancel()
	for {
		_, data, err := connB.Read(checkCtx)
		if err != nil {
			break
		}
		if strings.Contains(string(data), "match.opponent_disconnected") {
			t.Fatalf("unexpected false opponent_disconnected on session replacement: %s", string(data))
		}
	}
}

func TestSessionReplacementCancelsStaleQueue(t *testing.T) {
	t.Parallel()

	auth := &tokenAuthSupabase{
		users: map[string]*supabase.User{
			"tok-a": {ID: "u1", Role: "authenticated"},
		},
	}
	mm := matchmaker.New()
	app := server.NewServer(auth, server.Options{
		Logger:     slog.Default(),
		Matchmaker: mm,
		Rooms:      room.NewManager(nil),
		Store:      &fakeStore{ratings: map[string]int{"u1": 1200}},
	})
	srv := httptest.NewServer(app.Handler())
	defer srv.Close()

	connA1 := dialWS(t, srv.URL, "tok-a")
	readWS(t, connA1) // initial queue.status
	sendWS(t, connA1, "queue.join", map[string]any{
		"mode":         "ranked",
		"rows":         9,
		"cols":         6,
		"turn_seconds": 30,
	})
	if env := readWS(t, connA1); env.Type != "queue.status" {
		t.Fatalf("expected queued status, got %s", env.Type)
	}
	if !mm.IsQueued("u1") {
		t.Fatal("expected u1 to be queued before replacement")
	}

	connA2 := dialWS(t, srv.URL, "tok-a")
	if env := readWS(t, connA2); env.Type != "queue.status" {
		t.Fatalf("expected initial queue.status for replacement socket, got %s", env.Type)
	}
	if mm.IsQueued("u1") {
		t.Fatal("expected replacement session to cancel stale queue entry")
	}
	if env := readWS(t, connA1); env.Type != "session.replaced" {
		t.Fatalf("expected session.replaced on replaced socket, got %s", env.Type)
	}
}
