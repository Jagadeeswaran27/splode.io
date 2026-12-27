package lobby

import (
	"errors"
	"testing"
	"time"
)

func TestCreateAndValidateConfigs(t *testing.T) {
	t.Parallel()

	m := NewManager()

	// 6x4 is rejected for 3 and 4 players.
	for _, maxPlayers := range []int{3, 4} {
		_, err := m.Create(Player{UserID: "host"}, Config{
			MaxPlayers:  maxPlayers,
			Rows:        6,
			Cols:        4,
			TurnSeconds: 30,
		})
		if !errors.Is(err, ErrInvalidConfig) {
			t.Fatalf("expected ErrInvalidConfig for %d players on 6x4, got %v", maxPlayers, err)
		}
	}

	// Over 4 players is rejected.
	if _, err := m.Create(Player{UserID: "host"}, Config{
		MaxPlayers:  5,
		Rows:        12,
		Cols:        8,
		TurnSeconds: 30,
	}); !errors.Is(err, ErrInvalidConfig) {
		t.Fatalf("expected ErrInvalidConfig for 5 players, got %v", err)
	}

	// Valid 2-player 6x4 room produces a unique 5-digit unranked lobby.
	snap, err := m.Create(Player{UserID: "u1", Username: "Alice"}, Config{
		MaxPlayers:  2,
		Rows:        6,
		Cols:        4,
		TurnSeconds: 30,
	})
	if err != nil {
		t.Fatalf("Create failed: %v", err)
	}
	if len(snap.Code) != 5 {
		t.Fatalf("code length = %d, want 5 (%q)", len(snap.Code), snap.Code)
	}
	if snap.Mode != "casual" {
		t.Fatalf("mode = %q, want casual", snap.Mode)
	}
	if snap.HostID != "u1" || !snap.Players[0].IsHost {
		t.Fatalf("expected u1 to be host, got %+v", snap)
	}
}

func TestJoinMaxCapAndHostOnlyStart(t *testing.T) {
	t.Parallel()

	m := NewManager()
	snap, err := m.Create(Player{UserID: "u1", Username: "Host"}, Config{
		MaxPlayers:  4,
		Rows:        9,
		Cols:        6,
		TurnSeconds: 30,
	})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}

	// Host cannot start alone.
	if _, err := m.Start(snap.Code, "u1"); !errors.Is(err, ErrNotEnoughPlayers) {
		t.Fatalf("expected ErrNotEnoughPlayers, got %v", err)
	}

	for _, id := range []string{"u2", "u3", "u4"} {
		snap, err = m.Join(snap.Code, Player{UserID: id, Username: id})
		if err != nil {
			t.Fatalf("Join(%s): %v", id, err)
		}
	}
	if len(snap.Players) != 4 {
		t.Fatalf("player count = %d, want 4", len(snap.Players))
	}

	// 5th player rejected.
	if _, err := m.Join(snap.Code, Player{UserID: "u5"}); !errors.Is(err, ErrLobbyFull) {
		t.Fatalf("expected ErrLobbyFull, got %v", err)
	}

	// Non-host cannot start.
	if _, err := m.Start(snap.Code, "u2"); !errors.Is(err, ErrNotHost) {
		t.Fatalf("expected ErrNotHost, got %v", err)
	}

	// Host can start.
	started, err := m.Start(snap.Code, "u1")
	if err != nil {
		t.Fatalf("Start by host failed: %v", err)
	}
	if len(started.Players) != 4 {
		t.Fatalf("started players = %d, want 4", len(started.Players))
	}
	if _, exists := m.Get(snap.Code); exists {
		t.Fatal("expected lobby to be removed after Start")
	}
}

func TestLeaveTransfersHostAndSweep(t *testing.T) {
	t.Parallel()

	now := time.Date(2026, 12, 27, 12, 0, 0, 0, time.UTC)
	m := NewManager()
	m.nowFunc = func() time.Time { return now }

	snap, err := m.Create(Player{UserID: "u1"}, Config{
		MaxPlayers:  3,
		Rows:        9,
		Cols:        6,
		TurnSeconds: 30,
	})
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if _, err := m.Join(snap.Code, Player{UserID: "u2"}); err != nil {
		t.Fatalf("Join: %v", err)
	}

	// Host leaves -> u2 becomes host.
	updated, _, closed, ok := m.Leave("u1")
	if !ok || closed {
		t.Fatalf("expected lobby to remain open, closed=%v ok=%v", closed, ok)
	}
	if updated.HostID != "u2" {
		t.Fatalf("hostID = %q, want u2", updated.HostID)
	}

	// Disconnect u2 past grace window -> lobby emptied and deleted.
	m.MarkDisconnected("u2")
	now = now.Add(DefaultDisconnectGrace + time.Second)
	m.SweepExpired()
	if _, exists := m.Get(snap.Code); exists {
		t.Fatal("expected lobby to be removed after last player disconnect grace expired")
	}
}
