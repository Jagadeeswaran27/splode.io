package server_test

import (
	"context"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/server"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

type deletableAuthSupabase struct {
	tokenAuthSupabase
	mu      sync.Mutex
	deleted []string
}

func (d *deletableAuthSupabase) DeleteUser(_ context.Context, userID string) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.deleted = append(d.deleted, userID)
	return nil
}

func TestDeleteAccountEndpoint(t *testing.T) {
	t.Parallel()

	auth := &deletableAuthSupabase{
		tokenAuthSupabase: tokenAuthSupabase{
			users: map[string]*supabase.User{
				"tok-a": {ID: "u1", Role: "authenticated"},
				"tok-b": {ID: "u2", Role: "authenticated"},
			},
		},
	}
	mm := matchmaker.New()
	rooms := room.NewManager(nil)
	srv := server.NewServer(auth, server.Options{
		Logger:     slog.Default(),
		Matchmaker: mm,
		Rooms:      rooms,
		Store:      &fakeStore{ratings: map[string]int{"u1": 1200, "u2": 1200}},
	})
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	// 1. Unauthenticated request is rejected.
	req, _ := http.NewRequest(http.MethodDelete, ts.URL+"/v1/account", nil)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("delete account unauth: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("expected 401, got %d", resp.StatusCode)
	}

	// 2. Active match blocks deletion with 409 Conflict.
	activeRoom, err := rooms.Create(room.Config{
		MatchID:     "m-active",
		Mode:        "ranked",
		Rows:        6,
		Cols:        4,
		TurnSeconds: 30,
		Players: []room.Player{
			{UserID: "u1", Username: "A", SeatIndex: 0, Color: "#D4A44C", Rating: 1200},
			{UserID: "u2", Username: "B", SeatIndex: 1, Color: "#F5F0E8", Rating: 1200},
		},
	})
	if err != nil {
		t.Fatalf("create room: %v", err)
	}

	req, _ = http.NewRequest(http.MethodDelete, ts.URL+"/v1/account", nil)
	req.Header.Set("Authorization", "Bearer tok-a")
	resp, err = http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("delete account in match: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusConflict {
		t.Fatalf("expected 409 while in match, got %d", resp.StatusCode)
	}
	auth.mu.Lock()
	if len(auth.deleted) != 0 {
		t.Fatalf("expected no deletions on 409, got %+v", auth.deleted)
	}
	auth.mu.Unlock()

	// 3. Finish match, enqueue user, connect WS -> DELETE succeeds, cancels queue, kicks WS.
	res, err := activeRoom.Resign("u1")
	if err != nil {
		t.Fatalf("resign room: %v", err)
	}
	if err := rooms.Finish(context.Background(), "m-active", res); err != nil {
		t.Fatalf("finish room: %v", err)
	}
	if err := mm.Enqueue("u1", 1200, matchmaker.PoolKey{
		Mode: "ranked", Rows: 9, Cols: 6, TurnSeconds: 30,
	}); err != nil {
		t.Fatalf("enqueue: %v", err)
	}
	connA := dialWS(t, ts.URL, "tok-a")
	_ = readWS(t, connA)

	req, _ = http.NewRequest(http.MethodDelete, ts.URL+"/v1/account", nil)
	req.Header.Set("Authorization", "Bearer tok-a")
	resp, err = http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("delete account success: %v", err)
	}
	_ = resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200, got %d", resp.StatusCode)
	}
	if mm.IsQueued("u1") {
		t.Fatal("expected matchmaking queue entry to be canceled")
	}
	if env := readWS(t, connA); env.Type != "account.deleted" {
		t.Fatalf("expected account.deleted ws event, got %s", env.Type)
	}

	auth.mu.Lock()
	defer auth.mu.Unlock()
	if len(auth.deleted) != 1 || auth.deleted[0] != "u1" {
		t.Fatalf("expected u1 deleted once, got %+v", auth.deleted)
	}
}
