package server_test

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/server"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

type wsEnvelope struct {
	Type    string          `json:"type"`
	Payload json.RawMessage `json:"payload"`
}

func dialWS(t *testing.T, baseURL, token string) *websocket.Conn {
	t.Helper()
	wsURL := "ws" + strings.TrimPrefix(baseURL, "http") + "/ws?token=" + token
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, _, err := websocket.Dial(ctx, wsURL, nil)
	if err != nil {
		t.Fatalf("dial ws (%s): %v", token, err)
	}
	t.Cleanup(func() { _ = conn.Close(websocket.StatusNormalClosure, "") })
	return conn
}

func sendWS(t *testing.T, conn *websocket.Conn, msgType string, payload any) {
	t.Helper()
	var raw json.RawMessage
	if payload != nil {
		b, err := json.Marshal(payload)
		if err != nil {
			t.Fatalf("marshal payload: %v", err)
		}
		raw = b
	}
	b, err := json.Marshal(wsEnvelope{Type: msgType, Payload: raw})
	if err != nil {
		t.Fatalf("marshal envelope: %v", err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := conn.Write(ctx, websocket.MessageText, b); err != nil {
		t.Fatalf("write ws %s: %v", msgType, err)
	}
}

func readWS(t *testing.T, conn *websocket.Conn) wsEnvelope {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_, data, err := conn.Read(ctx)
	if err != nil {
		t.Fatalf("read ws: %v", err)
	}
	var env wsEnvelope
	if err := json.Unmarshal(data, &env); err != nil {
		t.Fatalf("decode ws envelope: %v", err)
	}
	return env
}

func TestWebSocketMultiplayerFlow(t *testing.T) {
	t.Parallel()

	auth := &tokenAuthSupabase{
		users: map[string]*supabase.User{
			"tok-a": {ID: "u1", Role: "authenticated"},
			"tok-b": {ID: "u2", Role: "authenticated"},
		},
	}
	store := &fakeStore{
		ratings: map[string]int{"u1": 1200, "u2": 1210},
	}
	app := server.NewServer(auth, server.Options{
		Logger:     slog.New(slog.DiscardHandler),
		Matchmaker: matchmaker.New(),
		Rooms:      room.NewManager(store),
		Store:      store,
	})

	srv := httptest.NewServer(app.Handler())
	defer srv.Close()

	connA := dialWS(t, srv.URL, "tok-a")
	if env := readWS(t, connA); env.Type != "queue.status" {
		t.Fatalf("expected initial queue.status for A, got %s", env.Type)
	}

	connB := dialWS(t, srv.URL, "tok-b")
	if env := readWS(t, connB); env.Type != "queue.status" {
		t.Fatalf("expected initial queue.status for B, got %s", env.Type)
	}

	// Player A queues -> queued.
	joinPayload := map[string]any{"mode": "ranked", "rows": 6, "cols": 4, "turn_seconds": 30}
	sendWS(t, connA, "queue.join", joinPayload)
	if env := readWS(t, connA); env.Type != "queue.status" {
		t.Fatalf("expected queued status for A, got %s", env.Type)
	}

	// Player B queues -> B gets queued, then BOTH receive match.found.
	sendWS(t, connB, "queue.join", joinPayload)
	if env := readWS(t, connB); env.Type != "queue.status" {
		t.Fatalf("expected queued status for B, got %s", env.Type)
	}

	foundA := readWS(t, connA)
	foundB := readWS(t, connB)
	if foundA.Type != "match.found" || foundB.Type != "match.found" {
		t.Fatalf("expected match.found for both, got A=%s B=%s", foundA.Type, foundB.Type)
	}

	var foundPayload struct {
		Snapshot room.Snapshot `json:"snapshot"`
	}
	if err := json.Unmarshal(foundA.Payload, &foundPayload); err != nil {
		t.Fatalf("decode match.found: %v", err)
	}
	matchID := foundPayload.Snapshot.MatchID
	firstPlayerID := foundPayload.Snapshot.Players[0].UserID

	firstConn, secondConn := connA, connB
	if firstPlayerID == "u2" {
		firstConn, secondConn = connB, connA
	}

	// Opening move broadcasts match.move_applied to BOTH players.
	sendWS(t, firstConn, "match.move", map[string]any{
		"match_id":    matchID,
		"row":         0,
		"col":         0,
		"turn_number": 0,
	})
	if env := readWS(t, firstConn); env.Type != "match.move_applied" {
		t.Fatalf("expected match.move_applied for mover, got %s", env.Type)
	}
	if env := readWS(t, secondConn); env.Type != "match.move_applied" {
		t.Fatalf("expected match.move_applied for opponent, got %s", env.Type)
	}

	// Resign broadcasts match.over to BOTH players and persists result.
	sendWS(t, secondConn, "match.resign", map[string]any{"match_id": matchID})
	if env := readWS(t, firstConn); env.Type != "match.over" {
		t.Fatalf("expected match.over for winner, got %s", env.Type)
	}
	if env := readWS(t, secondConn); env.Type != "match.over" {
		t.Fatalf("expected match.over for resigner, got %s", env.Type)
	}
	if len(store.results) != 1 {
		t.Fatalf("expected 1 persisted result, got %d", len(store.results))
	}
}
