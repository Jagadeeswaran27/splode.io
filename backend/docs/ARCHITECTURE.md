# Splode.io Backend Architecture

The Splode.io backend is a **zero-dependency Go `1.27.4` HTTP service** providing server-authoritative chain-reaction gameplay, skill-based matchmaking (chess.com-style expanding BP windows), OpenAPI 3.1 documentation, and durable persistence in **Supabase (Auth + Postgres)**.

---

## 1. High-Level Architecture

```mermaid
flowchart TD
    Client["Flutter Client / API Tester (JWT)"] -->|"HTTPS REST"| Server["Go HTTP Server (internal/server)"]
    Server -->|"JWT verification (/auth/v1/user)"| SupaAuth["Supabase Auth"]
    Server --> MM["Matchmaker (internal/matchmaker)"]
    Server --> RM["Room Manager (internal/room)"]
    RM --> Engine["Game Engine (internal/game)"]
    RM --> Rating["Elo/BP Rating (internal/rating)"]
    Server --> Store["Supabase Store (internal/store)"]
    Store --> SupaClient["Supabase HTTP Client (internal/supabase)"]
    SupaClient -->|"apikey: sb_secret_..."| PostgREST["Supabase PostgREST & RPC"]
    PostgREST --> PG["Postgres (profiles, matches, match_players, match_moves)"]
```

- **Hot path (in Go memory):** Live matchmaking queues, active boards, turn deadlines, move buffers, and disconnect timestamps. No Redis is required for v1; a single Go instance comfortably holds thousands of concurrent turn-based matches.
- **Durable milestones (in Supabase Postgres):** Written once when a match **starts** and atomically once when a match **finishes** (or resigns).

---

## 2. Directory Layout

```text
backend/
├── .air.toml                     # Live reload config (`air`, watches .go/.mod/.sum/.env)
├── .env                          # Local secrets (gitignored; never committed)
├── go.mod                        # Module definition (Go 1.27.4, zero external deps)
├── api/
│   ├── embed.go                  # //go:embed openapi.yaml -> api.OpenAPISpec
│   └── openapi.yaml              # OpenAPI 3.1 specification (v0.2.0)
├── cmd/
│   └── server/
│       └── main.go               # Startup, config, background ticker, graceful shutdown
├── docs/
│   └── ARCHITECTURE.md           # This document
├── migrations/
│   └── 001_multiplayer.sql       # Tables, indexes, RLS policies, record_match_result RPC
└── internal/
    ├── config/                   # Stdlib .env loader, env validation, slog secret redaction
    ├── game/                     # Pure Go port of Dart GameEngine (deterministic cascades)
    ├── matchmaker/               # Rating-aware queue pools with expanding BP windows
    ├── rating/                   # 1v1 Elo/BP calculation (K=32, clamped 0..99999)
    ├── room/                     # Active match state, turn idempotency, resign, reconnect
    ├── store/                    # SupabaseStore adapter (profiles, matches, RPC)
    ├── supabase/                 # Stdlib HTTPS client for Auth & PostgREST
    └── server/                   # Routes, auth, middleware, OpenAPI/Scalar docs, ticker loop
```

---

## 3. Package Responsibilities

| Package | Responsibility | Key Interfaces / Types |
| :--- | :--- | :--- |
| `cmd/server` | Entrypoint. Loads config, creates Supabase client, store, matchmaker, room manager, runs HTTP server (`5s`/`10s`/`10s`/`60s` timeouts), starts `RunMatchmaker` goroutine, handles graceful `SIGINT`/`SIGTERM` shutdown via `errCh`. | `main`, `run(logger)` |
| `internal/config` | Parses optional local `.env` (never overrides existing process env vars), validates `SUPABASE_URL` and `SUPABASE_SECRET_KEY`, parses `PORT` (default `8080`) and `ENABLE_DOCS` (default `false`). Redacts secret key via `slog.LogValuer`. | `Config`, `Load()` |
| `internal/supabase` | Zero-dependency HTTPS client for Supabase Auth and PostgREST. Allowlists `http`/`https` schemes, caps response reads (`1 MiB` decode / `64 KiB` drain), sends `sb_secret_...` strictly in `apikey` header. | `Client`, `User`, `Profile`, `RestGetRequest`, `RestPostRequest`, `ErrUnauthorized` |
| `internal/store` | Persists multiplayer milestones to Supabase without coupling `internal/room` to HTTP or Supabase. | `SupabaseStore` (`GetProfileRating`, `CreateMatch`, `RecordMatchResult`) |
| `internal/game` | Deterministic, server-authoritative port of `client/lib/domain/engine/game_engine.dart`. Validates turn ownership, bounds, and cell ownership; returns discrete cascade frames (`placement`, `in-flight`, `landed`). | `Cell`, `MoveRecord`, `State`, `NewState`, `CriticalMass`, `ValidateMove`, `ProcessMove` |
| `internal/rating` | Pure 1v1 Elo formula updating Blast Points (BP) based on rating difference, clamped to `[0, 99999]`. | `DefaultKFactor` (`32.0`), `Delta`, `Calculate` |
| `internal/matchmaker` | Thread-safe queue pools keyed by `(mode, rows, cols, turn_seconds)`. Prevents duplicate queueing and expands BP search window over wait time. | `PoolKey`, `Entry`, `Match`, `Matchmaker`, `SearchWindow` |
| `internal/room` | Manages active matches indexed by `matchID` and `userID` (for reconnect/resume). Enforces `turn_number` idempotency, buffers `PlayedMove` records, tracks disconnect grace (`45s`), handles resign, computes ranked Elo deltas (`0` for casual). | `Manager`, `Room`, `Config`, `Snapshot`, `Result`, `Recorder` |
| `internal/server` | Registers HTTP routes, JWT auth (`requireUser`), `securityHeaders` (`X-Content-Type-Options: nosniff`), `Cache-Control: no-store` on `/me`, structured `slog` request logging, typed JSON responses, `RunMatchmaker` `1s` ticker, and optional OpenAPI/Scalar docs. | `Server`, `Options`, `SupabaseClient`, `MatchStore` |
| `api` | Holds and embeds `openapi.yaml` directly into the compiled Go binary. | `OpenAPISpec` |

---

## 4. HTTP API Endpoints

| Method & Path | Auth | Purpose | Key Status Codes |
| :--- | :---: | :--- | :--- |
| `GET /healthz` | None | Liveness probe (does not call Supabase) | `200`, `405` |
| `GET /readyz` | None | Readiness probe (calls Supabase `/auth/v1/health`) | `200`, `503` |
| `GET /me` | Bearer JWT | Verifies caller JWT via `/auth/v1/user` | `200`, `401`, `502`, `503` |
| `POST /v1/queue/join` | Bearer JWT | Enqueues caller using authoritative `profiles.blast_points`; matches immediately if possible | `200` (matched), `202` (queued), `400`, `401`, `409` |
| `DELETE /v1/queue` | Bearer JWT | Cancels caller's active queue entry | `200`, `401` |
| `GET /v1/queue/status` | Bearer JWT | Returns `idle`, `queued`, or `matched` (with match snapshot) | `200`, `401` |
| `GET /v1/matches/active` | Bearer JWT | Returns caller's current active match snapshot (resume/reconnect) | `200`, `401`, `404` |
| `GET /v1/matches/{id}` | Bearer JWT | Returns match snapshot (participants only) | `200`, `401`, `403`, `404` |
| `POST /v1/matches/{id}/moves` | Bearer JWT | Submits `{ row, col, turn_number }`; returns cascade frames, snapshot, and optional final result | `200`, `400`, `401`, `403`, `404`, `409` |
| `POST /v1/matches/{id}/resign` | Bearer JWT | Forfeits match and persists final result | `200`, `401`, `403`, `404`, `409` |
| `GET /openapi.yaml` | None (`ENABLE_DOCS=true`) | Embedded OpenAPI 3.1 YAML spec | `200`, `404` |
| `GET /docs` | None (`ENABLE_DOCS=true`) | Interactive dark-mode Scalar API UI | `200`, `404` |

---

## 5. Matchmaking & Match Lifecycle

```mermaid
sequenceDiagram
    participant A as Player A
    participant B as Player B
    participant S as Go Server
    participant DB as Supabase Postgres

    A->>S: POST /v1/queue/join (JWT A)
    S->>DB: GetProfile(A) -> blast_points
    S-->>A: 202 queued

    B->>S: POST /v1/queue/join (JWT B)
    S->>DB: GetProfile(B) -> blast_points
    S->>DB: Insert matches + match_players (in_progress)
    S-->>B: 200 matched (snapshot)
    A->>S: GET /v1/queue/status (or WS push in Phase 2)
    S-->>A: 200 matched (snapshot)

    A->>S: POST /v1/matches/{id}/moves (turn_number: 0)
    S-->>A: 200 frames + updated snapshot

    Note over S: Winning move or resign
    S->>DB: RPC record_match_result (atomic transaction)
    DB-->>S: Updated matches, match_players, match_moves, profiles
```

### Expanding BP Search Window

| Wait Time | Allowed BP Difference |
| :---: | :---: |
| `0–5s` | `±100 BP` |
| `5–10s` | `±200 BP` |
| `10–20s` | `±350 BP` |
| `20–30s` | `±500 BP` |
| `30s+` | Uncapped (any waiting player in same pool) |

### Supported Pool Parameters

- **`mode`:** `ranked` or `casual` (default: `ranked`)
- **Board sizes:** `6×4`, `9×6` (default), `12×8`
- **`turn_seconds`:** `5–300` (default: `30`)

### Seat & Color Assignment

- `seat_index: 0` (`PlayerA`, first turn) → `#D4A44C` (Amber)
- `seat_index: 1` (`PlayerB`, second turn) → `#F5F0E8` (Cream)
- *Known follow-up:* `MatchOnce()` currently sorts ascending by rating (tie-break: earliest `JoinedAt`), so the lower-rated player gets first move. Randomizing seat assignment 50/50 with `crypto/rand` is recommended for ranked fairness.

---

## 6. Database Schema (`migrations/001_multiplayer.sql`)

| Table | Purpose | RLS Policy |
| :--- | :--- | :--- |
| `public.profiles` *(existing)* | Authoritative `blast_points`, `total_wins`, `total_losses` | Existing policies |
| `public.matches` | 1 row per online match (`mode`, grid, clock, `status`, `winner_id`, `end_reason`, `turn_count`, timestamps) | `SELECT` for participants (`TO authenticated`) |
| `public.match_players` | 1 row per player per match (`seat_index`, `color`, `rating_before/after/delta`, `result`); supports 2–4 players | `SELECT` for participants (`TO authenticated`) |
| `public.match_moves` | Move log batch-inserted once on match end for replay/analysis | `SELECT` for participants (`TO authenticated`) |

- **Atomic finalization:** `public.record_match_result(...)` runs inside a single Postgres transaction (`FOR UPDATE` lock on `matches` prevents double-finalization), updating `matches`, `match_players`, `profiles` (for `ranked`), and inserting `match_moves`. Execution is revoked from `public`/`anon`/`authenticated` and granted solely to `service_role`.

---

## 7. Security Model

- **Secret key separation:** `SUPABASE_SECRET_KEY` (`sb_secret_...`) lives strictly on the backend, is sent only in the `apikey` header (never `Authorization: Bearer`), and is redacted in `slog` output via `Config.LogValue()`.
- **User JWT verification:** Every `/me` and `/v1/*` endpoint verifies the caller's Supabase Auth JWT via `/auth/v1/user` and checks room participation (`403 Forbidden` for non-participants).
- **No client-trusted state:** Ratings, board state, move legality, cascade resolution, victory detection, and BP deltas are all computed server-side.
- **Metadata safety:** `user_metadata` is never used for authorization decisions.
- **Hardening:** Strict JSON decoding (`DisallowUnknownFields`, `64 KiB` request body cap), `1 MiB` upstream response cap, `X-Content-Type-Options: nosniff`, `Cache-Control: no-store` on `/me`, explicit HTTP server timeouts, and `ENABLE_DOCS=false` by default.

---

## 8. Configuration & Running Locally

Environment variables (loaded from `backend/.env` locally or host env vars in production):

| Variable | Required | Default | Description |
| :--- | :---: | :---: | :--- |
| `PORT` | No | `8080` | HTTP listen port |
| `SUPABASE_URL` | Yes | — | Supabase project base URL (`http`/`https`) |
| `SUPABASE_SECRET_KEY` | Yes | — | Server-only `sb_secret_...` key |
| `ENABLE_DOCS` | No | `false` | Serves `/docs` (Scalar UI) and `/openapi.yaml` |

```bash
cd backend
air                       # Live-reload dev server
go vet ./...              # Static checks
go test -race -cover ./... # Unit + API tests with race detector
```

---

## 9. Roadmap (Phase 2)

1. **WebSocket gateway (`internal/ws/`):** Add `coder/websocket` for real-time push events (`match.found`, `match.move_applied`, `match.opponent_disconnected`, `match.over`) reusing `matchmaker`, `room`, and `store` directly.
2. **Active timers & abandon forfeit:** Background loop enforcing turn clocks (`end_reason: timeout`) and disconnect grace periods (`45s` → `end_reason: abandon`).
3. **Fair seat randomization:** 50/50 `crypto/rand` coin flip when pairing players in `pairWaitingPlayers`.
4. **Match persistence retry & cleanup:** Handle transient Supabase failures cleanly on `CreateMatch` / `Finish`.
5. **Flutter client integration:** Connect Online Multiplayer UI to `/ws` and `/v1/matches/active`.
6. **Horizontal scaling (when needed):** Swap in-memory `matchmaker` / `room` registries behind interfaces for Redis sorted sets + Pub/Sub.
