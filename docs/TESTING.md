# Splode.io Testing Guide

This document explains how Splode.io verifies correctness, concurrency safety, and single-instance performance across both the **Dart client** and the **Go multiplayer backend**.

---

## 1. Cross-Engine Parity Testing (Dart ↔ Go)

The core chain-reaction game engine exists in **two languages**:

- **Go** (`backend/internal/game/engine.go`) runs online matches authoritatively.
- **Dart** (`client/lib/domain/engine/game_engine.dart`) runs offline, bot, and tutorial matches locally.

If a rule ever changes in one engine and not the other, online and offline games can silently diverge (different explosion order, wrong winner, or mismatched cell counts).

### How It Works

- **Shared golden fixture:** [`testdata/parity_scenarios.json`](../testdata/parity_scenarios.json) defines 6 exact board setups, move sequences, expected frame counts, and expected final board states:
  1. **`simple_placement_and_turn_switch`** — basic orb drop flips turn to Player 2.
  2. **`corner_explosion`** — corner hits critical mass `2`, clears itself, and captures both orthogonal neighbors.
  3. **`edge_explosion`** — edge hits critical mass `3` and captures all 3 neighbors.
  4. **`interior_explosion_captures_opponent`** — interior hits critical mass `4` and converts an opposing cell.
  5. **`multi_wave_post_win_cascade`** — winning move captures the opponent's last orb **and** keeps exploding the newly unstable corner cell.
  6. **`saturated_2x2_stops_at_post_win_cap`** — proves an infinite `2×2` chain reaction stops at the exact same `29`-frame cap (`maxPostWinCascades = 12`) in both engines.
- **Go runner:** [`backend/internal/game/parity_test.go`](../backend/internal/game/parity_test.go) runs all 6 scenarios against the Go engine.
- **Dart runner:** [`client/test/domain/engine/parity_test.dart`](../client/test/domain/engine/parity_test.dart) runs the **exact same file** against the Dart engine.
- Both test suites fail immediately if even a single cell, owner, turn count, winner, or frame count differs.

### Run Parity Tests Locally

```bash
# Go engine parity
cd backend && go test -v -run TestCrossEngineParity ./internal/game/...

# Dart engine parity
cd client && flutter test test/domain/engine/parity_test.dart
```

---

## 2. Concurrency Testing (`go test -race`)

In a real multiplayer server, many events happen **at the exact same millisecond**. Go's `-race` detector monitors every memory read and write across goroutines and fails if shared state is accessed unsafely.

### Room Races — [`backend/internal/room/concurrency_test.go`](../backend/internal/room/concurrency_test.go)

- **`TestConcurrentSameTurnMoves`**
  - Launches **24 goroutines** all attempting to play `turn_number: 0` at the exact same instant (simulating spam-tapping or duplicate network packets).
  - Verifies **exactly 1** move succeeds, **23** are rejected with `ErrStaleTurn` / `ErrWrongTurn`, and `turn_count` becomes `1`.
- **`TestConcurrentResignMoveAndExpire`**
  - Races **4 actions** simultaneously: Player 1 resigns, Player 2 resigns, disconnect grace expires (`CheckExpired`), and Player 1 submits a move.
  - Verifies the match finalizes **exactly once** so BP can never be double-awarded or double-deducted in Supabase.

### Matchmaker Races — [`backend/internal/matchmaker/concurrency_test.go`](../backend/internal/matchmaker/concurrency_test.go)

- **`TestConcurrentMatchmakerSafety`**
  - Spawns **120 players** calling `Enqueue` (and occasional `Cancel`) across 3 pools at the same time as **20 concurrent `MatchOnce()` ticks**.
  - Verifies:
    - No player is matched twice.
    - No player is matched with themselves.
    - No cross-pool mismatches occur (e.g., Ranked vs. Casual).
    - No matched player remains stuck in the queue.

### WebSocket Races — [`backend/internal/server/ws_concurrency_test.go`](../backend/internal/server/ws_concurrency_test.go)

- **`TestWebSocketSessionReplacementNoFalseDisconnect`**
  - Opens a **second** WebSocket for Player 1 while their first socket is still open (simulating a quick reconnect or network switch).
  - Verifies the new socket receives `match.state` and Player 2 does **not** receive a false `match.opponent_disconnected`.
  - *Real bug caught:* `old.conn.Close(...)` previously blocked synchronously in `registerWSClient` and stalled reconnects; it now closes asynchronously in a goroutine ([`ws.go`](../backend/internal/server/ws.go)).

### Run Concurrency Tests Locally

```bash
cd backend && go test -race -cover ./...
```

---

## 3. Load Testing & Micro-Benchmarks

Measures how fast and scalable a **single Go instance** is—producing real latency and memory numbers without hitting Supabase rate limits.

### Micro-Benchmarks (CPU & Memory Only, No Networking)

- [`backend/internal/game/engine_bench_test.go`](../backend/internal/game/engine_bench_test.go):
  - `BenchmarkProcessMoveSimple` — time & allocations for a normal move (`938.7 ns/op`, `4,912 B/op`, `37 allocs`).
  - `BenchmarkProcessMoveChainReaction` — time & allocations for a multi-cell cascade (`5.09 µs/op`, `24,736 B/op`, `166 allocs`).
- [`backend/internal/matchmaker/matchmaker_bench_test.go`](../backend/internal/matchmaker/matchmaker_bench_test.go):
  - `BenchmarkMatchOnce500Players` — measures how fast `MatchOnce` pairs 500 queued players.

```bash
cd backend && go test -bench=. -benchmem -run=^$ ./internal/game/... ./internal/matchmaker/...
```

### Full-Stack WebSocket Load Test — [`backend/cmd/loadtest/main.go`](../backend/cmd/loadtest/main.go)

- Spins up the **real Go HTTP + WebSocket server** with stubbed Supabase auth and store.
- Connects `2 × N` real WebSocket clients (`N` concurrent 1v1 matches), joins the real matchmaker, plays alternating valid moves, and resigns.
- Reports:
  - **Moves/sec throughput** — total valid moves processed & broadcast per second.
  - **RTT `p50` / `p95` / `p99`** — round-trip time from sending `match.move` to receiving `match.move_applied` (e.g., `p95 = 3.10ms` means 95% of moves completed in under `3.10ms`).
  - **Peak Heap Alloc** — Go heap RAM consumed during peak load.
  - **Peak Goroutines** — active lightweight threads.
  - **Errors** — dropped or failed connections (useful for spotting OS limits like file descriptors).

```bash
cd backend && go run ./cmd/loadtest -matches 250 -moves 6 -move-interval 150ms
```

### Baseline Sweep (Apple M5, darwin/arm64)

| Concurrent Matches (WS Conns) | Moves/sec | RTT `p50` | RTT `p95` | RTT `p99` | Peak Heap | Peak Goroutines | Errors |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `100` (`200`) | `645.8` | `359µs` | `4.70ms` | `8.84ms` | `11 MB` | `503` | `0` |
| `250` (`500`) | `1,604.7` | `209µs` | `3.10ms` | `4.70ms` | `27 MB` | `1,253` | `0` |
| `500` (`1,000`) | `2,547.1` | `624µs` | `4.72ms` | `6.41ms` | `43 MB` | `2,078` | `85`* |
| `1,000` (`2,000`) | `2,807.4` | `369µs` | `2.27ms` | `3.13ms` | `51 MB` | `2,323` | `536`* |

*\*Errors at `500`/`1,000` occurred because all `1,000–2,000` loopback WebSocket dials fired at the exact same instant against macOS's default listen backlog/file-descriptor limits.*

---

## 4. CI/CD Wiring

- **[`.github/workflows/backend-ci.yml`](../.github/workflows/backend-ci.yml):** Automatically runs `gofmt`, `go vet ./...`, and `go test -race -cover ./...` (including parity and concurrency tests) on every push/PR touching `backend/**` or `testdata/**`.
- **[`.github/workflows/nightly.yml`](../.github/workflows/nightly.yml):** Also triggers on `testdata/**` so changes to the shared parity fixture automatically run the Dart parity test as well.
- **`cmd/loadtest`** stays **manual** (`cd backend && go run ./cmd/loadtest ...`) so noisy shared GitHub runners do not cause flaky latency failures.
