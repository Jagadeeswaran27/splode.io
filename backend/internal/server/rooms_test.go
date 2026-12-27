package server

import (
	"context"
	"encoding/json"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/lobby"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

type stubRoomSupabase struct {
	users map[string]*supabase.User
}

func (s *stubRoomSupabase) HealthCheck(context.Context) error { return nil }

func (s *stubRoomSupabase) GetUser(_ context.Context, token string) (*supabase.User, error) {
	u, ok := s.users[token]
	if !ok {
		return nil, supabase.ErrUnauthorized
	}
	return u, nil
}

func readEvent(t *testing.T, ctx context.Context, conn *websocket.Conn) wsEnvelope {
	t.Helper()
	_, data, err := conn.Read(ctx)
	if err != nil {
		t.Fatalf("ws read: %v", err)
	}
	var env wsEnvelope
	if err := json.Unmarshal(data, &env); err != nil {
		t.Fatalf("unmarshal envelope: %v", err)
	}
	return env
}

func sendEvent(t *testing.T, ctx context.Context, conn *websocket.Conn, typ string, payload any) {
	t.Helper()
	var raw json.RawMessage
	if payload != nil {
		b, err := json.Marshal(payload)
		if err != nil {
			t.Fatalf("marshal payload: %v", err)
		}
		raw = b
	}
	b, err := json.Marshal(wsEnvelope{Type: typ, Payload: raw})
	if err != nil {
		t.Fatalf("marshal envelope: %v", err)
	}
	if err := conn.Write(ctx, websocket.MessageText, b); err != nil {
		t.Fatalf("ws write: %v", err)
	}
}

func TestWSCustomRoomFlow(t *testing.T) {
	t.Parallel()

	sb := &stubRoomSupabase{
		users: map[string]*supabase.User{
			"tok-host":  {ID: "u-host"},
			"tok-guest": {ID: "u-guest"},
		},
	}
	srv := NewServer(sb, Options{
		Rooms:   room.NewManager(nil),
		Lobbies: lobby.NewManager(),
	})
	ts := httptest.NewServer(srv.Handler())
	defer ts.Close()

	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	hostConn, _, err := websocket.Dial(ctx, wsURL+"?token=tok-host", nil)
	if err != nil {
		t.Fatalf("host dial: %v", err)
	}
	defer hostConn.Close(websocket.StatusNormalClosure, "")
	_ = readEvent(t, ctx, hostConn) // initial queue.status

	// Ranked custom room must be rejected.
	sendEvent(t, ctx, hostConn, "room.create", map[string]any{
		"mode":         "ranked",
		"max_players":  2,
		"rows":         6,
		"cols":         4,
		"turn_seconds": 30,
	})
	env := readEvent(t, ctx, hostConn)
	if env.Type != "error" {
		t.Fatalf("expected error for ranked custom room, got %s", env.Type)
	}

	// Valid unranked room creation returns 5-digit code.
	sendEvent(t, ctx, hostConn, "room.create", map[string]any{
		"max_players":  3,
		"rows":         9,
		"cols":         6,
		"turn_seconds": 30,
	})
	env = readEvent(t, ctx, hostConn)
	if env.Type != "room.updated" {
		t.Fatalf("expected room.updated, got %s (%s)", env.Type, string(env.Payload))
	}
	var created struct {
		Lobby lobby.Snapshot `json:"lobby"`
	}
	if err := json.Unmarshal(env.Payload, &created); err != nil {
		t.Fatalf("unmarshal room.updated: %v", err)
	}
	if len(created.Lobby.Code) != 5 || created.Lobby.Mode != "casual" {
		t.Fatalf("unexpected lobby: %+v", created.Lobby)
	}

	// Guest joins with the 5-digit code.
	guestConn, _, err := websocket.Dial(ctx, wsURL+"?token=tok-guest", nil)
	if err != nil {
		t.Fatalf("guest dial: %v", err)
	}
	defer guestConn.Close(websocket.StatusNormalClosure, "")
	_ = readEvent(t, ctx, guestConn) // initial queue.status

	sendEvent(t, ctx, guestConn, "room.join", map[string]any{"code": created.Lobby.Code})
	guestUpdated := readEvent(t, ctx, guestConn)
	hostUpdated := readEvent(t, ctx, hostConn)
	if guestUpdated.Type != "room.updated" || hostUpdated.Type != "room.updated" {
		t.Fatalf("expected room.updated on both clients, got guest=%s host=%s", guestUpdated.Type, hostUpdated.Type)
	}

	// Non-host cannot start the game.
	sendEvent(t, ctx, guestConn, "room.start", map[string]any{"code": created.Lobby.Code})
	guestErr := readEvent(t, ctx, guestConn)
	if guestErr.Type != "error" {
		t.Fatalf("expected error when non-host starts room, got %s", guestErr.Type)
	}

	// Host starts the game -> both receive match.found.
	sendEvent(t, ctx, hostConn, "room.start", map[string]any{"code": created.Lobby.Code})
	hostStart := readEvent(t, ctx, hostConn)
	guestStart := readEvent(t, ctx, guestConn)
	if hostStart.Type != "match.found" || guestStart.Type != "match.found" {
		t.Fatalf("expected match.found on both clients, got host=%s guest=%s", hostStart.Type, guestStart.Type)
	}
}
