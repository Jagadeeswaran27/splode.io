package room_test

import (
	"errors"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/game"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
)

func TestConcurrentSameTurnMoves(t *testing.T) {
	t.Parallel()

	mgr := room.NewManager(nil)
	r, err := mgr.Create(newTestConfig("m-race-move", "ranked", 6, 4))
	if err != nil {
		t.Fatalf("create room: %v", err)
	}

	const workers = 24
	var succeeded atomic.Int32
	var staleOrConflict atomic.Int32

	var wg sync.WaitGroup
	start := make(chan struct{})
	for i := range workers {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			<-start
			_, _, moveErr := r.ApplyMove("u1", 0, idx%4, 0)
			if moveErr == nil {
				succeeded.Add(1)
				return
			}
			if errors.Is(moveErr, room.ErrStaleTurn) || errors.Is(moveErr, game.ErrWrongTurn) {
				staleOrConflict.Add(1)
				return
			}
			t.Errorf("unexpected error from worker %d: %v", idx, moveErr)
		}(i)
	}
	close(start)
	wg.Wait()

	if succeeded.Load() != 1 {
		t.Fatalf("expected exactly 1 succeeding move, got %d", succeeded.Load())
	}
	if staleOrConflict.Load() != workers-1 {
		t.Fatalf("expected %d stale/conflict errors, got %d", workers-1, staleOrConflict.Load())
	}

	snap := r.Snapshot()
	if snap.State.TurnCount != 1 {
		t.Fatalf("expected turn_count=1, got %d", snap.State.TurnCount)
	}
}

func TestConcurrentResignMoveAndExpire(t *testing.T) {
	t.Parallel()

	mgr := room.NewManager(nil)
	cfg := newTestConfig("m-race-finish", "ranked", 6, 4)
	cfg.TurnSeconds = 1
	cfg.DisconnectGrace = 10 * time.Millisecond

	r, err := mgr.Create(cfg)
	if err != nil {
		t.Fatalf("create room: %v", err)
	}
	_ = r.MarkDisconnected("u2")
	time.Sleep(15 * time.Millisecond)

	var finishes atomic.Int32
	var wg sync.WaitGroup
	start := make(chan struct{})

	wg.Add(4)
	go func() {
		defer wg.Done()
		<-start
		if _, err := r.Resign("u1"); err == nil {
			finishes.Add(1)
		}
	}()
	go func() {
		defer wg.Done()
		<-start
		if _, err := r.Resign("u2"); err == nil {
			finishes.Add(1)
		}
	}()
	go func() {
		defer wg.Done()
		<-start
		if _, expired := r.CheckExpired(); expired {
			finishes.Add(1)
		}
	}()
	go func() {
		defer wg.Done()
		<-start
		if _, completed, err := r.ApplyMove("u1", 0, 0, 0); err == nil && completed != nil {
			finishes.Add(1)
		}
	}()

	close(start)
	wg.Wait()

	if finishes.Load() != 1 {
		t.Fatalf("expected match to finalize exactly once, got %d", finishes.Load())
	}
	if !r.Snapshot().State.IsGameOver {
		t.Fatal("expected match state to be game over")
	}
}
