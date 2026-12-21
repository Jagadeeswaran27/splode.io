package matchmaker_test

import (
	"fmt"
	"sync"
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
)

func TestConcurrentMatchmakerSafety(t *testing.T) {
	t.Parallel()

	mm := matchmaker.New()
	pools := []matchmaker.PoolKey{
		{Mode: "ranked", Rows: 6, Cols: 4, TurnSeconds: 15},
		{Mode: "ranked", Rows: 9, Cols: 6, TurnSeconds: 30},
		{Mode: "casual", Rows: 9, Cols: 6, TurnSeconds: 30},
	}

	const totalPlayers = 120
	var mu sync.Mutex
	matchedUsers := make(map[string]int, totalPlayers)

	var wg sync.WaitGroup
	// Concurrent enqueues and occasional cancels.
	for i := range totalPlayers {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			userID := fmt.Sprintf("u-%d", id)
			pool := pools[id%len(pools)]
			rating := 1200 + (id%5)*10
			_ = mm.Enqueue(userID, rating, pool, userID)
			if id%11 == 0 {
				mm.Cancel(userID)
			}
		}(i)
	}

	// Concurrent MatchOnce ticks racing against Enqueue/Cancel.
	for range 20 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for _, m := range mm.MatchOnce() {
				if m.PlayerA.UserID == m.PlayerB.UserID {
					t.Errorf("player matched with self: %s", m.PlayerA.UserID)
				}
				if m.PlayerA.Pool != m.PlayerB.Pool {
					t.Errorf("cross-pool match: %+v vs %+v", m.PlayerA.Pool, m.PlayerB.Pool)
				}
				mu.Lock()
				matchedUsers[m.PlayerA.UserID]++
				matchedUsers[m.PlayerB.UserID]++
				mu.Unlock()
			}
		}()
	}

	wg.Wait()

	// Drain remaining compatible pairs.
	for _, m := range mm.MatchOnce() {
		matchedUsers[m.PlayerA.UserID]++
		matchedUsers[m.PlayerB.UserID]++
	}

	for uid, count := range matchedUsers {
		if count != 1 {
			t.Fatalf("player %s matched %d times (expected 1)", uid, count)
		}
		if mm.IsQueued(uid) {
			t.Fatalf("matched player %s is still marked queued", uid)
		}
	}
}
