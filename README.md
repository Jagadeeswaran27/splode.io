# Splode.io

A tactical, turn-based chain reaction strategy game engineered with Flutter, Go, and Supabase.

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B.svg)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.13+-0175C2.svg)](https://dart.dev)
[![Go](https://img.shields.io/badge/Backend-Go%201.27+-00ADD8.svg)](https://go.dev)
[![Supabase](https://img.shields.io/badge/Database-Supabase-3ECF8E.svg)](https://supabase.com)
[![Nightly Build](https://img.shields.io/badge/Release-Nightly%20APK-orange.svg)](https://github.com/Jagadeeswaran27/splode.io/releases/tag/nightly)

---

## Table of Contents

- [Overview](#overview)
- [Game Mechanics](#game-mechanics)
  - [Objective](#objective)
  - [Placement Rules](#placement-rules)
  - [Critical Mass](#critical-mass)
  - [Chain Reaction Propagation](#chain-reaction-propagation)
  - [Elimination and Victory](#elimination-and-victory)
- [Key Features](#key-features)
- [System Architecture](#system-architecture)
  - [Directory Structure](#directory-structure)
  - [Engine Design](#engine-design)
  - [Realtime Multiplayer Backend](#realtime-multiplayer-backend)
- [Getting Started](#getting-started)
  - [Prerequisites](#prerequisites)
  - [Environment Configuration](#environment-configuration)
  - [Installation and Run](#installation-and-run)
  - [Running Tests](#running-tests)
- [Continuous Integration and Deployment](#continuous-integration-and-deployment)
- [License](#license)

---

## Overview

Splode.io is a deterministic, turn-based grid strategy game modeled after classic chain-reaction mathematics. Players take turns allocating energy orbs into cells on a bounded grid. When an accumulation of orbs exceeds a cell's critical mass, the cell detonates, dispersing kinetic energy into neighboring cells, converting opposing pieces, and triggering compounding cascade sequences across the board.

The repository is split into two parts:

- **`client/`**: A Flutter app built with Feature-First Clean Architecture, smooth cascade animations, Riverpod state management, and full offline resilience.
- **`backend/`**: An authoritative Go HTTP + WebSocket server handling real-time 1v1 matchmaking, server-side move validation, Blast Points (BP) Elo updates, disconnect/reconnect recovery, and Supabase persistence.

---

## Game Mechanics

### Objective

Eliminate all opponent orbs from the board. The last remaining player with orbs on the grid wins the match.

### Placement Rules

- Matches progress in alternating turns.
- On each turn, a player must place one orb into a valid cell.
- A cell is valid if:
  - It is currently unoccupied (unclaimed).
  - It is already owned by the active player.
- Placing an orb into an opponent-owned cell is invalid.

### Critical Mass

Critical Mass represents the maximum capacity of orbs a cell can sustain before detonating. The threshold is defined as the number of orthogonally adjacent neighbors (up, down, left, right):

| Cell Position | Adjacent Neighbors | Critical Mass (Explodes At) | Safe Capacity |
| :--- | :---: | :---: | :---: |
| Corner | 2 | 2 Orbs | 1 Orb |
| Edge | 3 | 3 Orbs | 2 Orbs |
| Interior | 4 | 4 Orbs | 3 Orbs |

### Chain Reaction Propagation

When an allocated orb causes a cell's count to reach its Critical Mass:

1. **Detonation:** The cell resets its orb count to zero and relinquishes its stored potential.
2. **Dispersion:** One kinetic orb is projected into each orthogonally adjacent neighbor.
3. **Conversion:** Any adjacent cell receiving a projected orb is captured by the detonating player, instantly converting all preexisting orbs in that cell to the active player's color.
4. **Cascading Evaluation:** If an adjacent cell reaches or exceeds its Critical Mass after receiving a projected orb, it immediately detonates in the subsequent sequence step, propagating a compounding chain reaction until the entire grid reaches mathematical equilibrium.

### Elimination and Victory

- **Immunity Period:** During the initial round (each player's first turn), players claim starting territory without risk of elimination.
- **Elimination Condition:** After their first turn, any player whose orbs are completely eliminated from the board is permanently eliminated from the match.
- **Victory Condition:** The match concludes when only one player controls orbs on the board.

---

## Key Features

- **Online 1v1 Multiplayer (BETA):**
  - Real-time **Ranked** and **Casual** matchmaking pools powered by an authoritative Go WebSocket server.
  - Configurable board sizes (`6x4`, `9x6`, `12x8`) and turn clocks (`15s` Blitz, `30s` Rapid, `60s` Classic) with expanding BP search windows.
  - Randomized 50/50 seat and color assignment, a `5s` VS match-found reveal (matched with a server-side start delay), and clock-skew-compensated turn timers.
  - Automatic WebSocket reconnect on network drops, auto-rejoin on app relaunch via `GET /v1/matches/active`, live disconnect countdowns (`45s` grace window), and full post-win cascade playback.

- **Local Pass and Play:**
  - Support for 2 to 4 players on a single device.
  - Configurable board dimensions: Small (6x4), Medium (9x6), and Large (12x8).
  - Custom player handles and distinct color identifiers.

- **Algorithmic AI Opponents:**
  - Four distinct difficulty tiers: Easy, Medium, Hard, and Expert.
  - Powered by a specialized bitboard-inspired evaluator (`FastBoard`) optimized for high-depth lookahead, chain reaction simulation, and positional stability scoring.

- **Interactive Academy with Lumi:**
  - Structured tutorial modules covering board fundamentals, critical mass manipulation, defensive positioning, and offensive chain setup.
  - Animated gesture prompts and contextual tactical guidance.

- **Authentication and Cloud Integration:**
  - Supabase integration supporting Google Sign-In and anonymous guest authentication.
  - Player profile tracking, including aggregate statistics and AI difficulty records.

- **Offline Resilience:**
  - Automatic network connectivity detection.
  - Complete offline fallback allowing unauthenticated local matches and AI play without interruption.

---

## System Architecture

Splode.io separates real-time server authority (Go) from rich presentation and offline gameplay (Flutter), sharing Supabase for authentication and durable storage.

### Directory Structure

```text
splode/
├── .github/workflows/          # CI/CD workflow definitions
├── docs/                       # Product and technical specifications
├── backend/                    # Authoritative Go HTTP + WebSocket server
│   ├── api/                    # OpenAPI 3.1 specification (openapi.yaml)
│   ├── cmd/server/             # Server entrypoint
│   ├── docs/                   # Backend architecture documentation
│   ├── migrations/             # Supabase SQL migrations (001_multiplayer.sql)
│   ├── .air.toml               # Live reload configuration for local dev
│   └── internal/
│       ├── config/             # Environment config loader
│       ├── game/               # Authoritative Go chain reaction engine
│       ├── matchmaker/         # Expanding-window BP queue matcher
│       ├── rating/             # 1v1 Elo Blast Points (BP) calculator
│       ├── room/               # Active match rooms, clocks, disconnect grace
│       ├── server/             # REST handlers, WebSocket gateway, middleware
│       ├── store/              # Supabase persistence adapter
│       └── supabase/           # Supabase Auth & PostgREST client
└── client/                     # Flutter application root
    ├── lib/
    │   ├── core/               # Cross-cutting foundational modules
    │   │   ├── config/         # Environment variable bindings and constants
    │   │   ├── router/         # Declarative navigation and authentication guards
    │   │   ├── services/       # Shared HTTP API client (BackendApiClient)
    │   │   ├── theme/          # Design system tokens and styling rules
    │   │   └── widgets/        # Shared presentation components
    │   │
    │   ├── domain/             # Framework-agnostic business logic
    │   │   ├── engine/         # Deterministic GameEngine and chain reaction solver
    │   │   └── models/         # GameState, Cell, FastBoard, MoveRecord, AIDifficulty
    │   │
    │   └── presentation/       # User interface layer
    │       ├── auth/           # Authentication screens and providers
    │       ├── core/           # Audio, connectivity, responsive utilities, shared widgets
    │       ├── game/           # Game board, local setup, AI selection, and tutorials
    │       └── online/         # Matchmaking, WS service, match models, live match UI
    │
    └── test/                   # Automated unit, domain, and widget test suites
```

### Engine Design

The core game logic lives in **both** the Flutter client (`client/lib/domain/engine/game_engine.dart`) and the Go backend (`backend/internal/game/engine.go`). Both operate as deterministic state machines with identical rules:

- **Frame-Based Cascades:** Each move returns a sequence of discrete `GameState` frames representing placement, orbs in flight, and settled cells—broadcast over WebSocket for online matches and rendered locally for offline play.
- **Complete Finishing Blasts:** After a player captures all opponent orbs, the engine continues exploding remaining unstable cells (capped at `12` extra waves to prevent infinite loops on saturated boards) before finalizing the match result.
- **Performance Optimization:** During chain reaction resolution, the Dart engine reuses a single mutable board buffer to minimize GC pressure during deep cascades.

### Realtime Multiplayer Backend

The Go backend (`backend/`) uses the standard library `net/http` server alongside [`github.com/coder/websocket`](https://github.com/coder/websocket) for real-time transport:

- **WebSocket Gateway (`GET /ws`):** Authenticates via Supabase JWT (`Authorization: Bearer <token>` or `?token=`), enforces single active sessions, runs `10s` keepalive pings, and exchanges typed JSON envelopes (`queue.join`, `queue.cancel`, `match.move`, `match.resign`, `match.found`, `match.state`, `match.move_applied`, `match.opponent_disconnected`, `match.opponent_reconnected`, `match.over`).
- **Authoritative Clocks & Recovery:** Snapshots include both `turn_deadline_ms` and `server_now_ms` so clients compensate for device clock skew. Disconnected players get a `45s` grace window (`abandon`) while the active turn clock (`timeout`) continues ticking; reconnecting resyncs the room immediately via `match.state`.
- **REST & Docs:** Exposes `GET /healthz`, `GET /readyz`, `GET /me`, `/v1/queue/*`, and `/v1/matches/*` (including `GET /v1/matches/active` for relaunch rejoin). When `ENABLE_DOCS=true`, interactive OpenAPI/Scalar docs are served at `/docs` and `/openapi.yaml`.

See [backend/docs/ARCHITECTURE.md](backend/docs/ARCHITECTURE.md) for the full backend design.

---

## Getting Started

### Prerequisites

- Flutter SDK: `>= 3.47.0` (with Dart SDK `>= 3.13.0`)
- Go: `>= 1.27.0` (for the multiplayer backend)
- Optional: [`air`](https://github.com/air-verse/air) for Go live-reload during development
- Java Development Kit (JDK): Version 17 (for Android compilation)
- Git command-line tools

### Environment Configuration

Create environment files for both the Flutter client and Go backend before running locally:

**1. Client (`client/.env`)**

```bash
cat <<EOF > client/.env
SUPABASE_URL=your_supabase_url
SUPABASE_ANON_KEY=your_supabase_anon_key
GOOGLE_WEB_CLIENT_ID=your_google_web_client_id
BACKEND_URL=http://127.0.0.1:8080
EOF
```

**2. Backend (`backend/.env`)**

```bash
cat <<EOF > backend/.env
PORT=8080
SUPABASE_URL=your_supabase_url
SUPABASE_SECRET_KEY=your_supabase_secret_key
ENABLE_DOCS=true
EOF
```

> Apply `backend/migrations/001_multiplayer.sql` in your Supabase SQL editor to create the multiplayer tables. Never commit `.env` files or secret keys.

### Installation and Run

1. Clone the repository:

   ```bash
   git clone https://github.com/Jagadeeswaran27/splode.io.git
   cd splode.io
   ```

2. Start the Go multiplayer backend:

   ```bash
   cd backend
   air                # Live reload (or: go run ./cmd/server)
   ```

   API docs are available at `http://127.0.0.1:8080/docs` when `ENABLE_DOCS=true`.

3. Run the Flutter client (in a separate terminal):

   ```bash
   cd client
   flutter pub get
   flutter run
   ```

   > **Android emulator / USB device tip:** Forward port `8080` so `BACKEND_URL=http://127.0.0.1:8080` works identically on both devices:
   > `adb -s <device-id> reverse tcp:8080 tcp:8080`
   > Debug Android builds include a debug-only `network_security_config.xml` allowing local `http://` and `ws://` connections; release builds continue to enforce HTTPS/WSS.

### Running Tests

Run both the Go backend (with race detector) and Flutter test suites:

```bash
# Backend
cd backend && go vet ./... && go test -race -cover ./...

# Client
cd client && dart analyze && flutter test
```

---

## Continuous Integration and Deployment

The repository uses GitHub Actions for continuous delivery via `.github/workflows/nightly.yml`:

- **Execution Trigger:** Automatically initiated on every push to `main` containing modifications inside `client/**`, or manually via `workflow_dispatch`.
- **Validation:** Executes code validation and test suites (`flutter test`).
- **Caching:** Multi-tier dependency caching covering the Flutter SDK, Dart packages (`~/.pub-cache` hashed against `client/pubspec.lock`), and Gradle build dependencies in `client/android/`.
- **Artifact Generation:** Compiles an optimized release APK and publishes it to the rolling [nightly release tag](https://github.com/Jagadeeswaran27/splode.io/releases/tag/nightly).

---

## License

All rights reserved. Licensing and distribution terms will be provided upon public release.
