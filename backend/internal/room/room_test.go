package room_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
)

type recordingStore struct {
	results []room.Result
}

func (s *recordingStore) RecordMatchResult(ctx context.Context, res room.Result) error {
	s.results = append(s.results, res)
	return nil
}

func newTestConfig(matchID, mode string, rows, cols int) room.Config {
	return room.Config{
		MatchID:     matchID,
		Mode:        mode,
		Rows:        rows,
		Cols:        cols,
		TurnSeconds: 30,
		Players: []room.Player{
			{UserID: "u1", SeatIndex: 0, Color: "#D4A44C", Rating: 1200},
			{UserID: "u2", SeatIndex: 1, Color: "#F5F0E8", Rating: 1200},
		},
	}
}

func TestRoomLifecycleAndIdempotency(t *testing.T) {
	t.Parallel()

	store := &recordingStore{}
	mgr := room.NewManager(store)

	r, err := mgr.Create(newTestConfig("m-1", "ranked", 2, 2))
	if err != nil {
		t.Fatalf("create room: %v", err)
	}

	// Duplicate active player rejected
	if _, err := mgr.Create(newTestConfig("m-2", "ranked", 2, 2)); !errors.Is(err, room.ErrAlreadyActive) {
		t.Fatalf("expected ErrAlreadyActive, got %v", err)
	}

	// Lookup by user works for reconnect
	if got, ok := mgr.GetByUser("u1"); !ok || got != r {
		t.Fatal("expected GetByUser to return active room")
	}

	// Turn 0 by u1
	if _, _, err := r.ApplyMove("u1", 0, 0, 0); err != nil {
		t.Fatalf("move 1 failed: %v", err)
	}
	// Duplicate/stale turn number rejected
	if _, _, err := r.ApplyMove("u2", 1, 1, 0); !errors.Is(err, room.ErrStaleTurn) {
		t.Fatalf("expected ErrStaleTurn, got %v", err)
	}
	// Finish 2x2 game (u2 wins)
	if _, _, err := r.ApplyMove("u2", 1, 1, 1); err != nil {
		t.Fatalf("move 2 failed: %v", err)
	}
	if _, _, err := r.ApplyMove("u1", 0, 1, 2); err != nil {
		t.Fatalf("move 3 failed: %v", err)
	}
	_, completed, err := r.ApplyMove("u2", 1, 1, 3)
	if err != nil {
		t.Fatalf("move 4 failed: %v", err)
	}
	if completed == nil {
		t.Fatal("expected match result on winning move")
	}
	if completed.WinnerID != "u2" || completed.EndReason != "elimination" {
		t.Fatalf("unexpected result: %+v", completed)
	}
	if completed.Players[0].RatingDelta != -16 || completed.Players[1].RatingDelta != 16 {
		t.Fatalf("unexpected Elo deltas: %+v", completed.Players)
	}
	if len(completed.Moves) != 4 {
		t.Fatalf("expected 4 recorded moves, got %d", len(completed.Moves))
	}

	// Persist and clean up room
	if err := mgr.Finish(context.Background(), "m-1", *completed); err != nil {
		t.Fatalf("finish room: %v", err)
	}
	if len(store.results) != 1 {
		t.Fatalf("expected 1 persisted result, got %d", len(store.results))
	}
	if _, ok := mgr.GetByUser("u1"); ok {
		t.Fatal("expected player removed from active tracking after finish")
	}
}

func TestRoomResignAndDisconnect(t *testing.T) {
	t.Parallel()

	mgr := room.NewManager(nil)
	r, err := mgr.Create(newTestConfig("m-resign", "casual", 9, 6))
	if err != nil {
		t.Fatalf("create room: %v", err)
	}

	if err := r.MarkDisconnected("u1"); err != nil {
		t.Fatalf("mark disconnected: %v", err)
	}
	if err := r.MarkReconnected("u1"); err != nil {
		t.Fatalf("mark reconnected: %v", err)
	}

	res, err := r.Resign("u1")
	if err != nil {
		t.Fatalf("resign: %v", err)
	}
	if res.WinnerID != "u2" || res.EndReason != "resign" {
		t.Fatalf("unexpected resign result: %+v", res)
	}
	// Casual matches do not change BP
	if res.Players[0].RatingDelta != 0 || res.Players[1].RatingDelta != 0 {
		t.Fatalf("expected zero rating delta for casual match, got %+v", res.Players)
	}
	if _, err := r.Resign("u2"); !errors.Is(err, room.ErrMatchFinished) {
		t.Fatalf("expected ErrMatchFinished, got %v", err)
	}
}

func TestRoomStartDelay(t *testing.T) {
	t.Parallel()

	mgr := room.NewManager(nil)
	cfg := newTestConfig("m-delay", "ranked", 6, 4)
	cfg.TurnSeconds = 15
	cfg.StartDelay = 10 * time.Second

	r, err := mgr.Create(cfg)
	if err != nil {
		t.Fatalf("create room: %v", err)
	}

	snap := r.Snapshot()
	if snap.ServerNowMS == 0 {
		t.Fatal("expected ServerNowMS to be populated")
	}
	remaining := snap.TurnDeadlineMS - snap.ServerNowMS
	if remaining < 24500 || remaining > 25500 {
		t.Fatalf("expected ~25000ms initial deadline (10s delay + 15s turn), got %dms", remaining)
	}
}
