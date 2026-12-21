// Command loadtest spawns virtual WebSocket player pairs against an in-process
// Splode.io Go server (with stubbed auth and store) to measure concurrent match
// capacity, move throughput, latency percentiles, heap usage, and goroutines.
//
// Usage:
//
//	go run ./cmd/loadtest -matches 250 -moves 6 -move-interval 250ms
package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"log/slog"
	"net/http/httptest"
	"runtime"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/coder/websocket"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/server"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

type envelope struct {
	Type    string          `json:"type"`
	Payload json.RawMessage `json:"payload"`
}

type stubAuth struct {
	mu    sync.RWMutex
	users map[string]*supabase.User
}

func (a *stubAuth) GetUser(_ context.Context, token string) (*supabase.User, error) {
	a.mu.RLock()
	u, ok := a.users[token]
	a.mu.RUnlock()
	if !ok {
		return nil, supabase.ErrUnauthorized
	}
	return u, nil
}

func (a *stubAuth) HealthCheck(_ context.Context) error { return nil }

type stubStore struct{}

func (s *stubStore) GetProfileRating(_ context.Context, userID string) (int, error) {
	return ratingForUser(userID), nil
}

func (s *stubStore) GetProfileSummary(_ context.Context, userID string) (string, int, error) {
	return userID, ratingForUser(userID), nil
}

func ratingForUser(userID string) int {
	var idx int
	_, _ = fmt.Sscanf(userID, "u-%d", &idx)
	pair := idx / 2
	// Space pairs >200 BP apart so each pair matches immediately with its partner
	// inside the real Matchmaker's initial ±100 BP search window.
	return 1000 + pair*250
}

func (s *stubStore) CreateMatch(_ context.Context, _ room.Config) error { return nil }

func (s *stubStore) RecordMatchResult(_ context.Context, _ room.Result) error { return nil }

func main() {
	numMatches := flag.Int("matches", 100, "number of concurrent 1v1 matches (2x WebSocket connections)")
	movesPerMatch := flag.Int("moves", 6, "number of moves played per match before resigning")
	moveInterval := flag.Duration("move-interval", 200*time.Millisecond, "delay between moves in a match")
	flag.Parse()

	totalPlayers := *numMatches * 2
	users := make(map[string]*supabase.User, totalPlayers)
	for i := range totalPlayers {
		tok := fmt.Sprintf("tok-%d", i)
		uid := fmt.Sprintf("u-%d", i)
		users[tok] = &supabase.User{ID: uid, Role: "authenticated"}
	}

	app := server.NewServer(
		&stubAuth{users: users},
		server.Options{
			Logger:     slog.New(slog.DiscardHandler),
			Matchmaker: matchmaker.New(),
			Rooms:      room.NewManager(&stubStore{}),
			Store:      &stubStore{},
		},
	)
	ts := httptest.NewServer(app.Handler())
	defer ts.Close()

	wsBase := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws?token="
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()

	var (
		latMu      sync.Mutex
		latencies  = make([]time.Duration, 0, *numMatches**movesPerMatch)
		errCount   atomic.Int64
		totalMoves atomic.Int64
		wg         sync.WaitGroup
	)

	startWall := time.Now()
	var peakHeapMB uint64
	var peakGoroutines int
	sampleStop := make(chan struct{})
	go func() {
		ticker := time.NewTicker(100 * time.Millisecond)
		defer ticker.Stop()
		for {
			select {
			case <-sampleStop:
				return
			case <-ticker.C:
				var ms runtime.MemStats
				runtime.ReadMemStats(&ms)
				if mb := ms.HeapAlloc / (1024 * 1024); mb > peakHeapMB {
					peakHeapMB = mb
				}
				if g := runtime.NumGoroutine(); g > peakGoroutines {
					peakGoroutines = g
				}
			}
		}
	}()

	for m := range *numMatches {
		wg.Add(1)
		go func(matchIdx int) {
			defer wg.Done()
			tokA := fmt.Sprintf("tok-%d", matchIdx*2)
			tokB := fmt.Sprintf("tok-%d", matchIdx*2+1)

			connA, _, err := websocket.Dial(ctx, wsBase+tokA, nil)
			if err != nil {
				errCount.Add(1)
				return
			}
			defer connA.Close(websocket.StatusNormalClosure, "")

			connB, _, err := websocket.Dial(ctx, wsBase+tokB, nil)
			if err != nil {
				errCount.Add(1)
				return
			}
			defer connB.Close(websocket.StatusNormalClosure, "")

			// Drain initial queue.status greetings.
			if _, err := readType(ctx, connA); err != nil {
				errCount.Add(1)
				return
			}
			if _, err := readType(ctx, connB); err != nil {
				errCount.Add(1)
				return
			}

			// Isolate each pair in a dedicated pool key? Use standard pools so we
			// also exercise the real Matchmaker with many players.
			join := map[string]any{"mode": "ranked", "rows": 6, "cols": 4, "turn_seconds": 30}
			if err := writeEnv(ctx, connA, "queue.join", join); err != nil {
				errCount.Add(1)
				return
			}
			if err := writeEnv(ctx, connB, "queue.join", join); err != nil {
				errCount.Add(1)
				return
			}

			snapA, err := waitForMatchFound(ctx, connA)
			if err != nil {
				errCount.Add(1)
				return
			}
			if _, err := waitForMatchFound(ctx, connB); err != nil {
				errCount.Add(1)
				return
			}

			// Play alternating moves on distinct empty cells so every move is valid.
			conns := map[string]*websocket.Conn{
				snapA.Players[0].UserID: connA,
				snapA.Players[1].UserID: connB,
			}
			// Wait: because Matchmaker can pair across pairs, derive actual socket
			// ownership strictly by the user ID who received this snapshot.
			_ = conns
			myID := fmt.Sprintf("u-%d", matchIdx*2)
			if snapA.Players[0].UserID != myID && snapA.Players[1].UserID != myID {
				errCount.Add(1)
				return
			}
			// For deterministic pair driving without cross-pair coordination,
			// simply resign after measuring initial match setup if paired externally.
			oppID := snapA.Players[0].UserID
			if oppID == myID {
				oppID = snapA.Players[1].UserID
			}
			if oppID != fmt.Sprintf("u-%d", matchIdx*2+1) {
				// Paired with another goroutine's player; let the move loop run on own turn.
				_ = writeEnv(ctx, connA, "match.resign", map[string]any{"match_id": snapA.MatchID})
				return
			}

			activeSnap := snapA
			for step := range *movesPerMatch {
				turnUser := activeSnap.State.CurrentPlayer()
				sender := connA
				receiver := connB
				if turnUser != myID {
					sender = connB
					receiver = connA
				}
				r := step / activeSnap.State.Cols
				c := step % activeSnap.State.Cols

				sentAt := time.Now()
				if err := writeEnv(ctx, sender, "match.move", map[string]any{
					"match_id":    activeSnap.MatchID,
					"row":         r,
					"col":         c,
					"turn_number": activeSnap.State.TurnCount,
				}); err != nil {
					errCount.Add(1)
					return
				}

				nextSnap, err := waitForMoveApplied(ctx, sender)
				if err != nil {
					errCount.Add(1)
					return
				}
				rtt := time.Since(sentAt)
				if _, err := waitForMoveApplied(ctx, receiver); err != nil {
					errCount.Add(1)
					return
				}

				latMu.Lock()
				latencies = append(latencies, rtt)
				latMu.Unlock()
				totalMoves.Add(1)
				activeSnap = nextSnap

				if *moveInterval > 0 {
					time.Sleep(*moveInterval)
				}
			}

			_ = writeEnv(ctx, connA, "match.resign", map[string]any{"match_id": activeSnap.MatchID})
		}(m)
	}

	wg.Wait()
	close(sampleStop)
	elapsed := time.Since(startWall)

	slices.Sort(latencies)
	fmt.Printf("=== Load Test Summary ===\n")
	fmt.Printf("Matches:          %d (%d WebSocket connections)\n", *numMatches, totalPlayers)
	fmt.Printf("Elapsed:          %s\n", elapsed.Round(time.Millisecond))
	fmt.Printf("Total Moves:      %d (%.1f moves/sec)\n", totalMoves.Load(), float64(totalMoves.Load())/elapsed.Seconds())
	fmt.Printf("Errors:           %d\n", errCount.Load())
	if len(latencies) > 0 {
		fmt.Printf("Move RTT p50:     %s\n", percentile(latencies, 0.50))
		fmt.Printf("Move RTT p95:     %s\n", percentile(latencies, 0.95))
		fmt.Printf("Move RTT p99:     %s\n", percentile(latencies, 0.99))
	}
	fmt.Printf("Peak Heap Alloc:  %d MB\n", peakHeapMB)
	fmt.Printf("Peak Goroutines:  %d\n", peakGoroutines)
}

func percentile(sorted []time.Duration, p float64) time.Duration {
	if len(sorted) == 0 {
		return 0
	}
	idx := int(float64(len(sorted)-1) * p)
	return sorted[idx].Round(time.Microsecond)
}

func writeEnv(ctx context.Context, conn *websocket.Conn, msgType string, payload any) error {
	raw, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	b, err := json.Marshal(envelope{Type: msgType, Payload: raw})
	if err != nil {
		return err
	}
	return conn.Write(ctx, websocket.MessageText, b)
}

func readType(ctx context.Context, conn *websocket.Conn) (string, error) {
	_, data, err := conn.Read(ctx)
	if err != nil {
		return "", err
	}
	var env envelope
	if err := json.Unmarshal(data, &env); err != nil {
		return "", err
	}
	return env.Type, nil
}

func waitForMatchFound(ctx context.Context, conn *websocket.Conn) (room.Snapshot, error) {
	for {
		_, data, err := conn.Read(ctx)
		if err != nil {
			return room.Snapshot{}, err
		}
		var env envelope
		if err := json.Unmarshal(data, &env); err != nil {
			return room.Snapshot{}, err
		}
		if env.Type == "match.found" {
			var p struct {
				Snapshot room.Snapshot `json:"snapshot"`
			}
			if err := json.Unmarshal(env.Payload, &p); err != nil {
				return room.Snapshot{}, err
			}
			return p.Snapshot, nil
		}
	}
}

func waitForMoveApplied(ctx context.Context, conn *websocket.Conn) (room.Snapshot, error) {
	for {
		_, data, err := conn.Read(ctx)
		if err != nil {
			return room.Snapshot{}, err
		}
		var env envelope
		if err := json.Unmarshal(data, &env); err != nil {
			return room.Snapshot{}, err
		}
		if env.Type == "match.move_applied" {
			var p struct {
				Snapshot room.Snapshot `json:"snapshot"`
			}
			if err := json.Unmarshal(env.Payload, &p); err != nil {
				return room.Snapshot{}, err
			}
			return p.Snapshot, nil
		}
		if env.Type == "error" {
			return room.Snapshot{}, fmt.Errorf("server error: %s", string(env.Payload))
		}
	}
}
