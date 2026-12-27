package room

import (
	"testing"
	"time"
)

func newCustomThreePlayerRoom(t *testing.T, now *time.Time) (*Manager, *Room) {
	t.Helper()
	mgr := NewManager(nil)
	mgr.nowFunc = func() time.Time { return *now }

	r, err := mgr.Create(Config{
		MatchID:     "custom-1",
		Mode:        "ranked", // Should be forced to "casual"
		RoomCode:    "12345",
		HostID:      "p1",
		Rows:        9,
		Cols:        6,
		TurnSeconds: 30,
		Players: []Player{
			{UserID: "p1", Username: "P1", SeatIndex: 0, Color: "#D4A44C", Rating: 1200},
			{UserID: "p2", Username: "P2", SeatIndex: 1, Color: "#F5F0E8", Rating: 1200},
			{UserID: "p3", Username: "P3", SeatIndex: 2, Color: "#14B8A6", Rating: 1200},
		},
	})
	if err != nil {
		t.Fatalf("Create custom room: %v", err)
	}
	return mgr, r
}

func TestCustomRoomForcesCasualAndTimeoutEliminatesPlayer(t *testing.T) {
	t.Parallel()

	now := time.Date(2026, 12, 27, 12, 0, 0, 0, time.UTC)
	mgr, r := newCustomThreePlayerRoom(t, &now)

	snap := r.Snapshot()
	if snap.Mode != "casual" {
		t.Fatalf("mode = %q, want casual", snap.Mode)
	}

	// p1 fails to move within 30s -> eliminated, match continues with p2 and p3.
	now = now.Add(30 * time.Second)
	ev, expired := r.CheckExpiryEvents()
	if !expired {
		t.Fatal("expected p1 timeout")
	}
	if ev.EliminatedUserID != "p1" || ev.Reason != "timeout" || ev.Result != nil {
		t.Fatalf("unexpected expiry event: %+v", ev)
	}
	if !r.IsEliminated("p1") {
		t.Fatal("expected p1 to be eliminated")
	}
	// p1 stays registered as a spectator.
	if _, ok := mgr.GetByUser("p1"); !ok {
		t.Fatal("expected eliminated player p1 to remain tracked as spectator")
	}
	// Disconnecting as a spectator does nothing.
	if err := r.MarkDisconnected("p1"); err != nil {
		t.Fatalf("spectator MarkDisconnected: %v", err)
	}
	if r.DisconnectDeadlineMS("p1") != 0 {
		t.Fatal("spectator must not get a disconnect deadline")
	}

	// p2 times out -> p3 wins, rating delta must be 0.
	now = now.Add(30 * time.Second)
	ev, expired = r.CheckExpiryEvents()
	if !expired || ev.Result == nil {
		t.Fatalf("expected match end on second elimination, got %+v", ev)
	}
	if ev.Result.WinnerID != "p3" || ev.Result.Mode != "casual" {
		t.Fatalf("unexpected result: %+v", ev.Result)
	}
	for _, p := range ev.Result.Players {
		if p.RatingDelta != 0 {
			t.Fatalf("expected 0 rating delta in custom room, got %+v", p)
		}
	}
	if len(ev.Result.Eliminations) != 2 {
		t.Fatalf("eliminations = %+v, want 2 entries", ev.Result.Eliminations)
	}
	if ev.Result.Eliminations[0].UserID != "p1" || ev.Result.Eliminations[0].Reason != "timeout" || ev.Result.Eliminations[0].AfterTurn != 0 {
		t.Fatalf("unexpected first elimination: %+v", ev.Result.Eliminations[0])
	}
	if ev.Result.Eliminations[1].UserID != "p2" || ev.Result.Eliminations[1].Reason != "timeout" || ev.Result.Eliminations[1].AfterTurn != 0 {
		t.Fatalf("unexpected second elimination: %+v", ev.Result.Eliminations[1])
	}
}

func TestCustomRoomOffTurnGraceIsOneMinute(t *testing.T) {
	t.Parallel()

	now := time.Date(2026, 12, 27, 12, 0, 0, 0, time.UTC)
	_, r := newCustomThreePlayerRoom(t, &now)

	// p2 is NOT active; disconnecting starts 60s window.
	if err := r.MarkDisconnected("p2"); err != nil {
		t.Fatalf("MarkDisconnected: %v", err)
	}
	wantDeadline := now.Add(60 * time.Second).UnixMilli()
	if got := r.DisconnectDeadlineMS("p2"); got != wantDeadline {
		t.Fatalf("deadline = %d, want %d", got, wantDeadline)
	}

	// Keep p1 moving so p1's turn clock doesn't fire first.
	now = now.Add(20 * time.Second)
	if _, _, err := r.ApplyMove("p1", 0, 0, 0); err != nil {
		t.Fatalf("p1 move: %v", err)
	}
	// p2 is now active, so p2 must NOT be killed by old off-turn clock — p2 gets full turn clock.
	if r.IsEliminated("p2") {
		t.Fatal("p2 should not be eliminated before turn timer expires")
	}
	// Test off-turn elimination directly on p3 while p1/p2 keep playing.
	if err := r.MarkDisconnected("p3"); err != nil {
		t.Fatalf("MarkDisconnected(p3): %v", err)
	}
	// Advance 20s -> p2 times out (eliminated), turn goes to p3? Instead check p3 stays alive at +45s.
	r.MarkReconnected("p2")
	now = now.Add(20 * time.Second)
	if _, _, err := r.ApplyMove("p2", 8, 5, 1); err != nil {
		t.Fatalf("p2 move: %v", err)
	}
	// Reset test on a clean room for exact 60s expiry.
	now2 := time.Date(2026, 12, 27, 13, 0, 0, 0, time.UTC)
	_, r2 := newCustomThreePlayerRoom(t, &now2)
	r2.cfg.TurnSeconds = 90
	r2.turnDeadline = now2.Add(90 * time.Second)
	if err := r2.MarkDisconnected("p3"); err != nil {
		t.Fatalf("MarkDisconnected(p3): %v", err)
	}
	now2 = now2.Add(59 * time.Second)
	if _, expired := r2.CheckExpiryEvents(); expired {
		t.Fatal("p3 should still have 1s left to reconnect")
	}
	now2 = now2.Add(1 * time.Second)
	ev, expired := r2.CheckExpiryEvents()
	if !expired || ev.EliminatedUserID != "p3" || ev.Reason != "abandon" {
		t.Fatalf("expected p3 abandon elimination at 60s, got %+v (expired=%v)", ev, expired)
	}
}

func TestCustomRoomOnTurnDisconnectResetsOnceToHostDuration(t *testing.T) {
	t.Parallel()

	now := time.Date(2026, 12, 27, 12, 0, 0, 0, time.UTC)
	_, r := newCustomThreePlayerRoom(t, &now)

	// 25s elapse into p1's 30s turn.
	now = now.Add(25 * time.Second)
	if err := r.MarkDisconnected("p1"); err != nil {
		t.Fatalf("MarkDisconnected(p1): %v", err)
	}

	// Turn deadline should reset to now + 30s (host-selected duration).
	wantReset := now.Add(30 * time.Second).UnixMilli()
	if got := r.Snapshot().TurnDeadlineMS; got != wantReset {
		t.Fatalf("turnDeadline after on-turn disconnect = %d, want %d", got, wantReset)
	}

	// Reconnect and disconnect again 10s later on the SAME turn: must NOT reset again.
	now = now.Add(10 * time.Second)
	_ = r.MarkReconnected("p1")
	_ = r.MarkDisconnected("p1")
	if got := r.Snapshot().TurnDeadlineMS; got != wantReset {
		t.Fatalf("second disconnect on same turn must not reset timer: got %d, want %d", got, wantReset)
	}

	// After the remaining 20s, p1 is eliminated.
	now = now.Add(20 * time.Second)
	ev, expired := r.CheckExpiryEvents()
	if !expired || ev.EliminatedUserID != "p1" || ev.Reason != "timeout" {
		t.Fatalf("expected p1 timeout elimination, got %+v (expired=%v)", ev, expired)
	}
}

func TestEliminatedSpectatorCanJoinAnotherRoomAndReturn(t *testing.T) {
	t.Parallel()

	now := time.Date(2026, 12, 27, 14, 0, 0, 0, time.UTC)
	mgr, roomA := newCustomThreePlayerRoom(t, &now)

	// Eliminate p1 via resign; p1 should leave active lock while staying a spectator.
	res, err := roomA.ResignOrEliminate("p1")
	if err != nil || res != nil {
		t.Fatalf("ResignOrEliminate(p1) = (%v, %v), want (nil, nil)", res, err)
	}
	detached := mgr.SyncEliminated(roomA)
	if len(detached) != 1 || detached[0] != "p1" {
		t.Fatalf("detached = %v, want [p1]", detached)
	}
	if _, playing := mgr.GetByUser("p1"); playing {
		t.Fatal("eliminated player must not stay locked in byUser")
	}
	if spec, ok := mgr.GetSpectating("p1"); !ok || spec != roomA {
		t.Fatal("eliminated player should stay attached as spectator of roomA")
	}

	// p1 can immediately enter room B while room A is still live.
	mgr.DetachSpectator("p1")
	roomB, err := mgr.Create(Config{
		MatchID:     "custom-2",
		Mode:        "casual",
		RoomCode:    "67890",
		HostID:      "p1",
		Rows:        6,
		Cols:        4,
		TurnSeconds: 30,
		Players: []Player{
			{UserID: "p1", Username: "P1", SeatIndex: 0, Color: "#D4A44C", Rating: 1200},
			{UserID: "p4", Username: "P4", SeatIndex: 1, Color: "#F5F0E8", Rating: 1200},
		},
	})
	if err != nil {
		t.Fatalf("eliminated spectator should be allowed to join roomB: %v", err)
	}
	// While playing room B, p1 must not receive room A broadcasts.
	for _, id := range mgr.AudienceIDs(roomA) {
		if id == "p1" {
			t.Fatal("p1 playing roomB must not be in roomA audience")
		}
	}

	// Once room B ends, p1 can re-attach to spectate room A by room code.
	resB, err := roomB.Resign("p4")
	if err != nil {
		t.Fatalf("resign roomB: %v", err)
	}
	if err := mgr.Finish(t.Context(), roomB.MatchID(), resB); err != nil {
		t.Fatalf("finish roomB: %v", err)
	}
	reattached, ok := mgr.AttachSpectator("12345", "p1")
	if !ok || reattached != roomA {
		t.Fatal("expected p1 to re-attach as spectator of roomA")
	}
	if !roomA.HasPlayer("p1") {
		t.Fatal("p1 must remain in roomA durable player list")
	}
}
