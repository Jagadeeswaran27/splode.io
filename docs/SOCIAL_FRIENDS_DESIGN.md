# Splode.io — Social & In-App Friends Design

> Status: **Ready for Phase 1 Implementation** (design finalized; no code changes yet)

This document captures the architectural plan for adding friends management and social play features to Splode.io using the existing **Supabase + Go WebSocket backend + Flutter** stack.

---

## 1. Decision: Why In-App Friends Instead of Facebook / Play Games?

For v1, **do not integrate Facebook Login (`user_friends`), Google Play Games Services (GPGS), or Apple Game Center** for friend discovery.

- **Existing Google Sign-In does not provide friends.** Standard Google OAuth returns identity only (`idToken`, name, email, avatar) — there is no social graph API for regular sign-in.
- **Facebook `user_friends`** only returns friends who *also* installed Splode and granted `user_friends`. It requires Meta App Review, business verification, a data-deletion endpoint, native SDKs, and many players decline to link Facebook.
- **Google Play Games Services** is **Android-only**. Supporting iOS would require a separate **Apple Game Center** integration, forcing two native friend graphs to be merged into Supabase.

### Comparison

| Option | Platforms | Extra SDK / App Review | Returns Only App Users? | v1 Choice |
| --- | --- | --- | --- | --- |
| **In-app + Share Link / Friend Code** | Android, iOS, Web | None | Yes | **Yes** |
| **Google Play Games** | Android only | Play Console + GPGS SDK | Yes | Later (only if adding GPGS Achievements) |
| **Apple Game Center** | iOS only | App Store Connect + GameKit | Yes | Later (only if adding Game Center Achievements) |
| **Facebook `user_friends`** | Android, iOS, Web | Meta App Review + Business Verification + FB SDK | Yes | No |

### Recommended Discovery Flow (v1)

1. **Unique Username Search** (reusing `profiles.username`).
2. **Short Friend Code (Copy/Paste in Phase 1)** — 6-char unambiguous alphanumeric omitting `0/O/1/I/L` (e.g. `K7M9P2`, optionally displayed as `SPL-K7M9P2`). Deep links (`splode.io/add/<code>`) are deferred until the domain is owned.
3. **Post-match "Add Friend"** button after online matches and in Battle Log / Replay.

---

## 2. Responsibility Split

```mermaid
flowchart LR
    UI["Flutter Client (presentation/social)"] --> SVC["SocialService (data/services)"]
    SVC --> SB["Supabase (Postgres + RLS + RPCs)"]
    SVC --> GO["Go Backend (ws.go + room.Manager)"]
    SB --> DB["friendships / profiles / match_players"]
    GO --> LIVE["Presence / Direct Challenges"]
```

| Layer | Owns | Why |
| --- | --- | --- |
| **Supabase (Postgres + RPCs)** | Friends graph, pending requests, blocks, username/code search, head-to-head stats, friends leaderboard | Persistent data with RLS; follows the existing `SECURITY DEFINER` RPC pattern (`005_atomic_bp_rpcs.sql`). Zero Go backend changes needed for Phase 1. |
| **Go Backend (`ws.go` / `room.Manager`)** | Online / in-match presence, direct **Friend Duel** challenges, rematch | Hot, ephemeral state. `ws.go` already tracks active connections and `room.Manager` already creates `Room`s — friend challenges simply bypass `matchmaker`. |
| **Flutter Client** | `domain/models/social_models.dart`, `data/services/social_service.dart`, `presentation/social/` | Matches the current pure-Dart domain + Riverpod 3 `Notifier` architecture and reuses `SplodeSegmentedControl`, `SplodeDialog`, and `ProfileMenuTile`. |

---

## 3. Proposed Database Design (`backend/migrations/006_social_friends.sql`)

### Enum

Consistent with `004_add_db_enums.sql`:

```sql
create type public.friendship_status as enum ('pending', 'accepted', 'blocked');
```

### Table: `public.friendships`

- `id uuid primary key default gen_random_uuid()`
- `requester_id uuid not null references public.profiles(id) on delete cascade`
- `addressee_id uuid not null references public.profiles(id) on delete cascade`
- `status public.friendship_status not null default 'pending'`
- `created_at timestamptz not null default now()`
- `updated_at timestamptz not null default now()`
- `check (requester_id <> addressee_id)`
- **Unique canonical pair index** to prevent duplicate reverse rows (`A→B` and `B→A`):

  ```sql
  create unique index idx_friendships_unique_pair
    on public.friendships (
      least(requester_id, addressee_id),
      greatest(requester_id, addressee_id)
    );
  ```

### Optional Discovery Fields on `public.profiles`

- `friend_code text unique` (immutable 6-char unambiguous alphanumeric code, e.g. `K7M9P2`, omitting `0/O/1/I/L` — ~887M combinations; stored without any `SPL-` display prefix).
- Index for case-insensitive username search (`pg_trgm` GIN index or lowercase prefix index).

### Security (RLS + RPCs)

- **RLS:** Authenticated users can only `SELECT` rows where they are `requester_id` or `addressee_id` (hiding `blocked` rows from the blocked user).
- **Direct table writes revoked.** All mutations go through `SECURITY DEFINER` RPCs (same pattern as `005_atomic_bp_rpcs.sql`):
  - `send_friend_request(p_target_id uuid)`
  - `respond_friend_request(p_friendship_id uuid, p_accept boolean)`
  - `remove_friend(p_friend_id uuid)`
  - `block_user(p_target_id uuid)`
  - `unblock_user(p_target_id uuid)`
  - `search_players(p_query text)` (excludes blocked users and existing friends)
  - `get_friend_h2h_stats(p_friend_id uuid)` (derives `W–L–D` from existing `matches` + `match_players`)

---

## 4. Game-Specific Social Touchpoints

1. **Post-match "Add Friend" & Rematch**
   - Placed on `OnlineMatchOverOverlay` and inside `OnlineHistoryCard` / `OnlineMatchReplayScreen` next to the opponent.
2. **Direct Friend Challenges (Casual Only)**
   - WebSocket event `challenge.send { target_user_id, rows, cols, turn_seconds }` stored in Go memory with a **30–60 s TTL**.
   - Recommended to stay **casual / unranked** to prevent BP boosting / win-trading.
   - On `challenge.accept`, Go bypasses `matchmaker` and calls the same `room.Manager` creation path used by `match.found`.
3. **Head-to-Head Stats & Friends Leaderboard**
   - No new tables required — derived from existing `matches`, `match_players`, and `profiles.blast_points`.
4. **Presence (`offline` / `online` / `in_match`) — App-Wide via Persistent Foreground Go WS**
   - **Decision:** Use a single persistent foreground **Go WebSocket** (`ws.go`) rather than Supabase Realtime Presence so presence and live challenges share one connection and one exact source of truth (`room.Manager` already knows who is `in_match`).
   - **Lifecycle:** Connect after sign-in when the app is active (`AppLifecycleState.resumed`), and disconnect on background (`AppLifecycleState.paused`) or logout so AFK/minimized players correctly show as `offline` and battery/sockets aren't wasted.
   - **Fan-out:** On connect, Go sends a single initial snapshot of which accepted friends are currently `online` or `in_match`. Thereafter, Go sends friend-scoped `presence.update { user_id, status }` events **only** to that player's online accepted friends (on connect, disconnect, match start, and match end).
   - **Trade-offs:** Prevents Fly.io auto-stop from sleeping the Go machine while users have the app open (which also keeps matchmaking warm). If scaling horizontally across multiple Go instances later, add Redis pub/sub for cross-instance fan-out.

---

## 5. Flutter Client Structure

- `client/lib/domain/models/social_models.dart` — Pure Dart models (`FriendEntry`, `FriendRequest`, `FriendH2hStats`, `FriendPresence`, `ChallengeInvite`).
- `client/lib/data/services/social_service.dart` — Supabase RPC wrappers + challenge/presence integration via `supabaseClientProvider`.
- `client/lib/presentation/social/`:
  - `providers/social_provider.dart` — Riverpod 3 `Notifier` providers.
  - `screens/friends_screen.dart` — Tabs (`FRIENDS | REQUESTS | ADD`) reusing `SplodeSegmentedControl`.
  - Entry tile in `ProfileScreen` reusing `ProfileMenuTile`.
  - "Add Friend" action on `OnlineMatchOverOverlay` and replay/history cards.

---

## 6. Phased Rollout

- **Phase 1 — Friends Core (Supabase + Flutter only):** `006_social_friends.sql`, username/code search, send/accept/decline/remove/block, `FriendsScreen`, `ProfileScreen` entry, and post-match / Battle Log "Add Friend".
- **Phase 2 — Stats & Leaderboard (SQL + UI only):** Head-to-head `W–L–D` vs each friend and Friends Leaderboard sorted by BP.
- **Phase 3 — Live Play With Friends (Go WS + Flutter):** Online/in-match presence and direct casual challenges (30–60 s TTL).
- **Phase 4 — Optional Later:** Push notifications (FCM/APNs) for offline requests/challenges, and quick-reaction emotes in matches (preferable over free-text chat to minimize moderation burden).

---

## 7. Finalized Decisions

| Topic | Decision |
| --- | --- |
| **Friend discovery** | In-app friends + username search + share link / friend code (no Facebook, GPGS, or Game Center in v1). |
| **Friend code format** | 6-char unambiguous alphanumeric omitting `0/O/1/I/L` (e.g. `K7M9P2`; optionally displayed as `SPL-K7M9P2`). |
| **Private room codes** | Out of scope for this plan (separate ticket later). |
| **Presence** | App-wide via persistent foreground **Go WebSocket** (`ws.go`), friend-scoped `presence.update` events. |
| **Guest accounts** | Allow `is_guest = true` accounts to use friends. |
| **Direct challenges** | Strictly **casual / unranked** (no BP changes). |
| **Chat** | Skip free-text chat in v1 (quick reactions/emotes deferred to Phase 4). |
| **Share / invite link** | **Copy/paste friend code** in Phase 1 (`splode.io` not owned yet); OS deep links deferred. |
| **Mutual pending request** | Auto-accept into `accepted` when both players send requests to each other. |
| **Blocking semantics** | Removes any existing friendship and hides the blocker from search/requests; unblocking does not auto-re-friend. |
| **Abuse caps** | Enforced in RPCs: max **200** accepted friends and **50** outgoing pending requests per user. |
