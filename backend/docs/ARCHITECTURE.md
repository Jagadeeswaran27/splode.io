# Splode.io Backend Architecture

The Splode.io backend is a **Go `1.27.4` HTTP + WebSocket service** providing server-authoritative chain-reaction gameplay, skill-based matchmaking (chess.com-style expanding BP windows), real-time WebSocket push updates, OpenAPI 3.1 documentation, and durable persistence in **Supabase (Auth + Postgres)**.

The only external dependency is [`github.com/coder/websocket`](https://github.com/coder/websocket) for WebSocket transport; HTTP routing, JSON, config, logging, and Supabase REST/Auth all use the Go standard library.

---

## 1. High-Level Architecture

```mermaid
flowchart TD
    Client["Flutter Client / API Tester (JWT)"] -->|"HTTPS REST + WSS /ws"| Server["Go HTTP + WS Server (internal/server)"]
    Server -->|"JWT verification (/auth/v1/user)"| SupaAuth["Supabase Auth"]
    Server --> MM["Matchmaker (internal/matchmaker)"]
    Server --> RM["Room Manager (internal/room)"]
    RM --> Engine["Game Engine (internal/game)"]
    RM --> Rating["Elo/BP Rating (internal/rating)"]
    Server --> Store["Supabase Store (internal/store)"]
    Store --> SupaClient["Supabase HTTP Client (internal/supabase)"]
    SupaClient -->|"apikey: sb_secret_..."| PostgREST["Supabase PostgREST & RPC"]
    PostgREST --> PG["Postgres (profiles, matches, match_players, match_replays)"]
```

- **Hot path (in Go memory):** Live matchmaking queues, WebSocket client registry, active boards, turn deadlines, move buffers, and disconnect timestamps. No Redis is required for v1; a single Go instance comfortably handles hundreds to thousands of concurrent turn-based matches.
- **Durable milestones (in Supabase Postgres):** Written once when a match **starts** and atomically once when a match **finishes** (elimination, resign, timeout, or abandon).

---

## 2. Directory Layout

```text
backend/
├── .air.toml                     # Live reload config (`air`, watches .go/.mod/.sum/.env)
├── .env                          # Local secrets (gitignored; never committed)
├── go.mod                        # Module definition (Go 1.27.4 + coder/websocket)
├── api/
│   ├── embed.go                  # //go:embed openapi.yaml -> api.OpenAPISpec
│   └── openapi.yaml              # OpenAPI 3.1 specification (v0.2.0)
├── cmd/
│   ├── server/
│   │   └── main.go               # Startup, config, background ticker, graceful shutdown
│   └── loadtest/
│       └── main.go               # Standalone WebSocket load test CLI (stubbed auth/store)
├── docs/
│   └── ARCHITECTURE.md           # This document
├── migrations/
│   └── 001_multiplayer.sql       # Tables, indexes, RLS policies, record_match_result RPC
└── internal/
    ├── config/                   # Stdlib .env loader, env validation, slog secret redaction
    ├── game/                     # Deterministic Go engine + parity fixture runner + benchmarks
    ├── matchmaker/               # Rating-aware queue pools + concurrency tests + benchmarks
    ├── rating/                   # 1v1 Elo/BP calculation (K=32, clamped 0..99999)
    ├── room/                     # Active match state, clocks, grace timers, concurrency tests
    ├── store/                    # SupabaseStore adapter (profiles, matches, RPC)
    ├── supabase/                 # Stdlib HTTPS client for Auth & PostgREST
    └── server/                   # REST handlers, WebSocket gateway (ws.go), middleware, docs
```

---

## 3. Package Responsibilities

| Package | Responsibility | Key Interfaces / Types |
| :--- | :--- | :--- |
| `cmd/server` | Entrypoint. Loads config, creates Supabase client, store, matchmaker, room manager, runs HTTP/WS server (`5s`/`10s`/`10s`/`60s` timeouts), starts `RunMatchmaker` goroutine, handles graceful `SIGINT`/`SIGTERM` shutdown. | `main`, `run(logger)` |
| `cmd/loadtest` | Manual standalone load generator spawning `2×N` virtual WebSocket clients against an in-process server with stubbed auth/store; reports throughput, RTT `p50`/`p95`/`p99`, peak heap, and goroutines. | CLI (`-matches`, `-moves`, `-move-interval`) |
| `internal/config` | Parses optional local `.env` (never overrides process env vars), validates `SUPABASE_URL` and `SUPABASE_SECRET_KEY`, parses `PORT` (default `8080`) and `ENABLE_DOCS` (default `false`). Redacts secret key via `slog.LogValuer`. | `Config`, `Load()` |
| `internal/supabase` | Stdlib HTTPS client for Supabase Auth and PostgREST. Allowlists `http`/`https` schemes, caps response reads (`1 MiB` decode / `64 KiB` drain), sends `sb_secret_...` strictly in `apikey` header. | `Client`, `User`, `Profile`, `RestGetRequest`, `RestPostRequest`, `ErrUnauthorized` |
| `internal/store` | Persists multiplayer milestones to Supabase without coupling `internal/room` to HTTP or Supabase. | `SupabaseStore` (`GetProfileSummary`, `GetProfileRating`, `CreateMatch`, `RecordMatchResult`) |
| `internal/game` | Deterministic, server-authoritative engine matching `client/lib/domain/engine/game_engine.dart`. Returns discrete cascade frames (`placement`, `in-flight`, `landed`) and continues post-win blasts with board-state cycle detection (up to `maxPostWinCascades = 40`). | `Cell`, `MoveRecord`, `State`, `NewState`, `CriticalMass`, `ValidateMove`, `ProcessMove` |
| `internal/rating` | Pure 1v1 Elo formula updating Blast Points (BP) based on rating difference, clamped to `[0, 99999]`. Casual matches always record `0` delta. | `DefaultKFactor` (`32.0`), `Delta`, `Calculate` |
| `internal/matchmaker` | Thread-safe queue pools keyed by `(mode, rows, cols, turn_seconds)`. Stores `Username`, prevents duplicate queueing, supports `IsQueued`, and expands BP search window over wait time. | `PoolKey`, `Entry`, `Match`, `Matchmaker`, `SearchWindow` |
| `internal/room` | Manages active matches indexed by `matchID` and `userID` (for reconnect/resume). Enforces `turn_number` idempotency, buffers `PlayedMove` records, supports `StartDelay`, emits `ServerNowMS` for clock-skew compensation, tracks disconnect grace (`45s`), and enforces expiry via `CheckExpired()`. | `Manager`, `Room`, `Config`, `Snapshot`, `Result`, `Recorder` |
| `internal/server` | Registers HTTP routes + `GET /ws` WebSocket gateway, JWT auth, `securityHeaders`, `statusRecorder` (with `Unwrap()` for WS hijack), `slog` request logging, `RunMatchmaker` `1s` ticker (pairing + `sweepExpiredRooms`), 50/50 `crypto/rand` seat randomization, and optional OpenAPI/Scalar docs. | `Server`, `Options`, `SupabaseClient`, `MatchStore` |
| `api` | Holds and embeds `openapi.yaml` directly into the compiled Go binary. | `OpenAPISpec` |

---

## 4. HTTP API Endpoints

| Method & Path | Auth | Purpose | Key Status Codes |
| :--- | :---: | :--- | :--- |
| `GET /healthz` | None | Liveness probe (does not call Supabase) | `200`, `405` |
| `GET /readyz` | None | Readiness probe (calls Supabase `/auth/v1/health`) | `200`, `503` |
| `GET /me` | Bearer JWT | Verifies caller JWT via `/auth/v1/user` | `200`, `401`, `502`, `503` |
| `GET /ws` | Bearer JWT or `?token=` | Realtime WebSocket gateway for matchmaking & gameplay | `101`, `401`, `502`, `503` |
| `POST /v1/queue/join` | Bearer JWT | Enqueues caller using authoritative `profiles.blast_points` | `200` (matched), `202` (queued), `400`, `401`, `409` |
| `DELETE /v1/queue` | Bearer JWT | Cancels caller's active queue entry | `200`, `401` |
| `GET /v1/queue/status` | Bearer JWT | Returns `idle`, `queued`, or `matched` (with snapshot) | `200`, `401` |
| `GET /v1/matches/active` | Bearer JWT | Returns caller's current active match snapshot (used by client for relaunch rejoin) | `200`, `401`, `404` |
| `GET /v1/matches/{id}` | Bearer JWT | Returns match snapshot (participants only) | `200`, `401`, `403`, `404` |
| `POST /v1/matches/{id}/moves` | Bearer JWT | Submits `{ row, col, turn_number }`; returns cascade frames, snapshot, and optional result | `200`, `400`, `401`, `403`, `404`, `409` |
| `POST /v1/matches/{id}/resign` | Bearer JWT | Forfeits match and persists final result | `200`, `401`, `403`, `404`, `409` |
| `GET /openapi.yaml` | None (`ENABLE_DOCS=true`) | Embedded OpenAPI 3.1 YAML spec | `200`, `404` |
| `GET /docs` | None (`ENABLE_DOCS=true`) | Interactive dark-mode Scalar API UI | `200`, `404` |

---

## 5. WebSocket Protocol (`internal/server/ws.go`)

Every message uses the JSON envelope `{ "type": "<event>", "payload": { ... } }`:

- **Auth:** `Authorization: Bearer <jwt>` header or `?token=<jwt>` query parameter.
- **Limits & keepalive:** `64 KiB` read limit, `5s` write timeout, **`10s` ping interval** (detects silent mobile drops in `~10–15s`).
- **Session replacement:** Connecting a second socket for the same `userID` marks `old.replaced = true` (preventing false `match.opponent_disconnected` events) and closes the stale socket **asynchronously** so a half-open TCP socket never stalls the replacement connection's `match.state` resync.
- **Disconnect handling:** Dropping a socket removes the user from the matchmaking queue; if they are in an active room, it starts the `45s` grace timer and notifies the opponent. Reconnecting before expiry clears the timer and immediately sends `match.state`.

| Direction | Event Type | Payload / Behavior |
| :---: | :--- | :--- |
| C → S | `queue.join` | `{ mode, rows, cols, turn_seconds }`; loads authoritative username & BP, enqueues, tries immediate pair |
| C → S | `queue.cancel` | Removes caller from queue |
| C → S | `match.move` | `{ match_id, row, col, turn_number }`; validates & broadcasts cascade frames to both players |
| C → S | `match.resign` | `{ match_id }`; finalizes match, persists result, broadcasts `match.over` |
| S → C | `queue.status` | `{ status: "idle" \| "queued", queue_size }` (sent on connect when not in a match and on queue updates) |
| S → C | `match.found` | `{ snapshot }` broadcast to both players when paired |
| S → C | `match.state` | `{ snapshot }` sent on reconnect to resync active room state |
| S → C | `match.move_applied` | `{ frames, snapshot }` broadcast to both players after a valid move |
| S → C | `match.opponent_disconnected` | `{ user_id, grace_seconds }` |
| S → C | `match.opponent_reconnected` | `{ user_id }` |
| S → C | `match.over` | `{ result, snapshot }` broadcast on elimination, resign, timeout, or abandon |
| S → C | `error` | `{ code, message }` |

---

## 6. Matchmaking, Clocks & Match Lifecycle

```mermaid
sequenceDiagram
    participant A as Player A (WS)
    participant B as Player B (WS)
    participant S as Go Server
    participant DB as Supabase Postgres

    A->>S: queue.join (JWT A)
    S->>DB: GetProfileSummary(A)
    S-->>A: queue.status (queued)

    B->>S: queue.join (JWT B)
    S->>DB: GetProfileSummary(B)
    S->>S: 50/50 crypto/rand coinFlip() for seats & colors
    S->>DB: Insert matches + match_players (in_progress)
    S-->>A: match.found (snapshot + server_now_ms + 5s StartDelay)
    S-->>B: match.found (snapshot + server_now_ms + 5s StartDelay)

    A->>S: match.move (turn_number: 0)
    S-->>A: match.move_applied (frames + snapshot)
    S-->>B: match.move_applied (frames + snapshot)

    Note over S: Elimination / resign / timeout / abandon
    S->>DB: RPC record_match_result (atomic transaction)
    S-->>A: match.over (result + snapshot)
    S-->>B: match.over (result + snapshot)
```

### Expanding BP Search Window

| Wait Time | Allowed BP Difference |
| :---: | :---: |
| `0–5s` | `±100 BP` |
| `5–10s` | `±200 BP` |
| `10–20s` | `±350 BP` |
| `20–30s` | `±500 BP` |
| `30s+` | Uncapped (any waiting player in same pool) |

### Supported Pool Parameters & Seats

- **`mode`:** `ranked` or `casual` (default: `ranked`)
- **Board sizes:** `6×4`, `9×6` (default), `12×8`
- **`turn_seconds`:** `5–300` (default: `30`)
- **Seat & color randomization:** `coinFlip()` (`crypto/rand`) assigns seats 50/50: `seat_index: 0` (first move) gets `#D4A44C` (Amber), `seat_index: 1` gets `#F5F0E8` (Cream).
- **Start delay:** `matchStartDelay = 5 * time.Second` offsets Player 1's initial `turn_deadline_ms` so they receive a full turn clock after the client's `5s` VS reveal animation.
- **Clock-skew compensation:** Every `room.Snapshot` includes `server_now_ms`; clients compute remaining time using `serverOffsetMs = server_now_ms - received_at_ms` so devices with skewed system clocks display identical timers.
- **Expiry sweeper:** `RunMatchmaker` ticks every `1s` to pair waiting players and call `CheckExpired()` on active rooms (`abandon` after `45s` disconnected, or `timeout` when `turn_deadline` elapses — whichever happens first).

---

## 7. Database Schema (`migrations/001_multiplayer.sql`)

| Table | Purpose | RLS Policy |
| :--- | :--- | :--- |
| `public.profiles` *(existing)* | Authoritative `blast_points`, `total_wins`, `total_losses` | Existing policies |
| `public.matches` | 1 row per online match (`mode`, grid, clock, `status`, `winner_id`, `end_reason`, `turn_count`, timestamps) | `SELECT` for participants (`TO authenticated`) |
| `public.match_players` | 1 row per player per match (`seat_index`, `color`, `rating_before/after/delta`, `result`); supports 2–4 players | `SELECT` for participants (`TO authenticated`) |
| `public.match_replays` | Compact `[[seat_index, row, col], ...]` move array written once on match end for replay (`migrations/011_match_replays.sql`) | `SELECT` for participants (`TO authenticated`) |

- **Atomic finalization:** `public.record_match_result(...)` runs inside a single Postgres transaction (`FOR UPDATE` lock on `matches` prevents double-finalization), updating `matches`, `match_players`, `profiles` (for `ranked`), and inserting 1 row into `match_replays`. Execution is revoked from `public`/`anon`/`authenticated` and granted solely to `service_role`.

---

## 8. Security Model

- **Secret key separation:** `SUPABASE_SECRET_KEY` (`sb_secret_...`) lives strictly on the backend, is sent only in the `apikey` header (never `Authorization: Bearer`), and is redacted in `slog` output via `Config.LogValue()`.
- **User JWT verification:** Every `/me`, `/ws`, and `/v1/*` endpoint verifies the caller's Supabase Auth JWT via `/auth/v1/user` and enforces room participation (`403 Forbidden` for non-participants).
- **No client-trusted state:** Ratings, usernames, board state, move legality, cascade resolution, victory detection, clocks, and BP deltas are all computed server-side.
- **Hardening:** Strict JSON decoding (`DisallowUnknownFields`, `64 KiB` body cap), `64 KiB` WS read limit, `1 MiB` upstream response cap, `X-Content-Type-Options: nosniff`, `Cache-Control: no-store` on `/me`, explicit HTTP timeouts, and `ENABLE_DOCS=false` by default.
- **Production follow-up:** Restrict `OriginPatterns` in `websocket.Accept` to deployed web origin(s) before serving browser clients in production.

---

## 9. Testing, Benchmarks & Load Results

For full descriptions of every test scenario, concurrency check, benchmark, and load-test metric, see [`docs/TESTING.md`](../../docs/TESTING.md).

### Test Suites

| Layer | Location | What It Verifies |
| :--- | :--- | :--- |
| **Cross-Engine Parity** | `testdata/parity_scenarios.json`, `internal/game/parity_test.go`, `client/test/domain/engine/parity_test.dart` | Executes the same golden scenarios (placement, corner/edge/interior blasts, capture, post-win blast completion, saturated `2×2` cycle stop at `13` frames, 3-player wipe) on both Go and Dart engines. |
| **Room Concurrency** | `internal/room/concurrency_test.go` | 24 goroutines racing same-turn moves (exactly 1 succeeds); simultaneous resign/move/expiry racing (finalizes exactly once). |
| **Matchmaker Concurrency** | `internal/matchmaker/concurrency_test.go` | 120 concurrent players racing `Enqueue`/`Cancel` against 20 `MatchOnce` ticks across 3 pools (no duplicate/self/cross-pool matches or orphaned entries). |
| **WebSocket Concurrency** | `internal/server/ws_concurrency_test.go` | Session replacement while old socket stays open (immediate `match.state` resync, zero false `match.opponent_disconnected`). |
| **Micro-Benchmarks** | `internal/game/engine_bench_test.go`, `internal/matchmaker/matchmaker_bench_test.go` | CPU & allocation profiling for `ProcessMove` and `MatchOnce`. |
| **Load Test CLI** | `cmd/loadtest/main.go` | Manual end-to-end WebSocket stress test with stubbed auth/store. |

### Measured Results (Apple M5, darwin/arm64)

| Benchmark | Result |
| :--- | :--- |
| `BenchmarkProcessMoveSimple` | `938.7 ns/op` (`4,912 B/op`, `37 allocs`) |
| `BenchmarkProcessMoveChainReaction` | `5.09 µs/op` (`24,736 B/op`, `166 allocs`) |

| Concurrent Matches (WS Conns) | Moves/sec | RTT `p50` | RTT `p95` | RTT `p99` | Peak Heap | Peak Goroutines | Errors |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `100` (`200`) | `645.8` | `359µs` | `4.70ms` | `8.84ms` | `11 MB` | `503` | `0` |
| `250` (`500`) | `1,604.7` | `209µs` | `3.10ms` | `4.70ms` | `27 MB` | `1,253` | `0` |
| `500` (`1,000`) | `2,547.1` | `624µs` | `4.72ms` | `6.41ms` | `43 MB` | `2,078` | `85`* |
| `1,000` (`2,000`) | `2,807.4` | `369µs` | `2.27ms` | `3.13ms` | `51 MB` | `2,323` | `536`* |

*\*Errors at `500`/`1,000` came from bursting all `1,000–2,000` simultaneous loopback dials at once against macOS's default listen backlog/FD limits.*

### Commands & CI

```bash
cd backend
air                                        # Live-reload dev server
gofmt -l . && go vet ./...                 # Format & static checks
go test -race -cover ./...                 # Unit, parity, & concurrency tests
go test -bench=. -benchmem -run=^$ ./internal/game/... ./internal/matchmaker/...
go run ./cmd/loadtest -matches 250 -moves 6 -move-interval 150ms
```

CI runs automatically via [`.github/workflows/backend-ci.yml`](../../.github/workflows/backend-ci.yml) on every push/PR touching `backend/**` or `testdata/**` (`gofmt`, `go vet`, `go test -race -cover ./...`). Load tests remain manual to avoid noisy shared-runner latency variance.

---

## 10. Configuration & Future Scaling

| Variable | Required | Default | Description |
| :--- | :---: | :---: | :--- |
| `PORT` | No | `8080` | HTTP/WS listen port |
| `SUPABASE_URL` | Yes | — | Supabase project base URL (`http`/`https`) |
| `SUPABASE_SECRET_KEY` | Yes | — | Server-only `sb_secret_...` key |
| `ENABLE_DOCS` | No | `false` | Serves `/docs` (Scalar UI) and `/openapi.yaml` |

**Future follow-ups:**

- Restrict WebSocket `OriginPatterns` in production if supporting Flutter Web.
- Add retry/dead-letter handling for transient Supabase persistence failures on `CreateMatch` / `Finish`.
- Swap in-memory `matchmaker` / `room` registries behind interfaces for Redis sorted sets + Pub/Sub when scaling horizontally past a single Go instance.
