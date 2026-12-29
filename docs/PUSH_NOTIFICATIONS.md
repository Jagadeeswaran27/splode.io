# Splode.io — Push Notifications Architecture

> Status: **Implemented (Android FCM HTTP v1)** · Issue [#38](https://github.com/Jagadeeswaran27/splode.io/issues/38)

This document describes Splode.io's push notification architecture across the **Flutter Android client**, **Supabase Postgres & Database Webhooks**, the **Go backend on Fly.io**, and **Firebase Cloud Messaging (FCM HTTP v1)**.

---

## 1. Goals & Supported Scenarios

| Scenario | Trigger | `data.type` | Settings Toggle (`public.profiles`) | Tap Destination |
| --- | --- | --- | --- | --- |
| **Friend Request Sent** | `INSERT` on `public.friendships` (`status = 'pending'`) | `friend_request` | `notify_friend_requests` | `/profile/friends?tab=requests` |
| **Friend Request Accepted** | `UPDATE` on `public.friendships` (`pending` → `accepted`) | `friend_accept` | `notify_friend_requests` | `/profile/friends?tab=friends` |
| **Friendly Match Invite** | WS `challenge.send` when recipient WS is offline | `challenge_invite` | `notify_match_invites` | Opens app & reconnects WS (`replayPendingChallenge`) |

### Key Design Choices

- **Android-first** (`com.splode.app`), with schema (`platform` check `'android' | 'ios'`) ready for iOS later.
- **Single Go sender using pure stdlib FCM HTTP v1** (`backend/internal/push/fcm.go`) — zero new Go dependencies, no Supabase Edge Functions needed.
- **Optional at startup**: If `FCM_SERVICE_ACCOUNT_JSON` or `PUSH_WEBHOOK_SECRET` is omitted locally, the Go server boots normally without push delivery.
- **Consistent `challengeTTL = 60s`**: Gives offline recipients time to tap the notification, reopen the app, reconnect the WebSocket, and receive the replayed invite.

---

## 2. End-to-End Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    actor Sender as Sender App
    participant Recipient as Recipient App (Android)
    participant Supabase as Supabase (DB + Webhook)
    participant Go as Go Backend (Fly.io)
    participant FCM as FCM HTTP v1 (Google)

    Note over Recipient,Supabase: 1. Token Registration & Sign-Out Lifecycle
    Recipient->>Recipient: Sign in (or launch already signed in)
    Recipient->>FCM: Request OS permission & get FCM token
    FCM-->>Recipient: device token
    Recipient->>Supabase: RPC upsert_device_token(token, "android")
    Supabase-->>Recipient: Upserted in public.device_tokens
    Note right of Recipient: Token refresh re-runs upsert.<br/>Sign-out calls delete_device_token(token).

    Note over Sender,FCM: 2. Friend Request & Friend Accepted Push
    Sender->>Supabase: INSERT/UPDATE public.friendships
    Supabase->>Go: Webhook POST /internal/push/social (X-Webhook-Secret)
    Go->>Go: Constant-time secret check & payload parse
    Go-->>Supabase: 200 OK
    Go->>Supabase: Fetch actor username, prefs & device_tokens
    alt notify_friend_requests is true
        loop For each device token
            Go->>FCM: POST messages:send (OAuth2 RS256 Bearer JWT)
            alt Token UNREGISTERED / SENDER_ID_MISMATCH / 404
                FCM-->>Go: 404 / error body
                Go->>Supabase: Delete stale token from device_tokens
            else Delivered
                FCM-->>Recipient: Android notification (channel: splode_social)
            end
        end
    end
    Recipient->>Recipient: Tap notification
    Note right of Recipient: friend_request -> /profile/friends?tab=requests<br/>friend_accept -> /profile/friends?tab=friends

    Note over Sender,FCM: 3. Friendly Match Invite (60s TTL)
    Sender->>Go: WS challenge.send
    Go->>Go: Store pendingChallenge (expiresAt = now + 60s)
    Go-->>Sender: WS challenge.sent
    alt Recipient WS is online
        Go-->>Recipient: WS challenge.incoming (in-app banner)
    else Recipient WS is offline (and pushSender configured)
        Go->>Supabase: Fetch notify_match_invites & device_tokens
        opt notify_match_invites is true
            Go->>FCM: POST messages:send (type: challenge_invite)
            FCM-->>Recipient: Android notification (channel: splode_social)
            Recipient->>Go: Tap notification -> app opens & reconnects WS
            Go-->>Recipient: replayPendingChallenge (WS challenge.incoming)
        end
    end
```

---

## 3. Database Schema & RPCs (`backend/migrations/014_push_notifications.sql`)

### Profile Columns

Added to `public.profiles`:

- `notify_friend_requests boolean not null default true` (governs both `friend_request` and `friend_accept`)
- `notify_match_invites boolean not null default true` (governs `challenge_invite`)

### Table: `public.device_tokens`

- `id uuid primary key default gen_random_uuid()`
- `user_id uuid not null references public.profiles(id) on delete cascade`
- `token text not null unique`
- `platform text not null check (platform in ('android', 'ios'))`
- `updated_at timestamptz not null default now()`
- Indexed on `user_id` (`idx_device_tokens_user_id`).
- RLS enabled with `select` and `delete` owner policies (`(select auth.uid()) = user_id`).

### Authenticated RPCs (`SECURITY DEFINER`, `search_path = ''`)

- `public.upsert_device_token(p_token, p_platform)`: Inserts or transfers ownership on token conflict (`on conflict (token) do update set user_id = excluded.user_id, ...`).
- `public.delete_device_token(p_token)`: Removes only the caller's token (`where user_id = v_user_id and token = v_token`).
- `public.update_notification_preferences(p_friend_requests, p_match_invites)`: Updates the caller's boolean toggles on `public.profiles`.

### Multi-Device & Account-Switch Behavior

- **Multiple devices, one account**: Each device stores its own row (`token` is unique, not `user_id`). `sendPushToUser` fans out to every token for that user.
- **Sign out on one device**: Deletes only that device's token; other devices continue receiving pushes.
- **Different account on same device**: `upsert_device_token` reassigns the existing token row to the new `user_id`, even if the previous session did not sign out cleanly.
- **Uninstalled app / invalidated token**: FCM `404`, `UNREGISTERED`, or `SENDER_ID_MISMATCH` triggers automatic deletion from `public.device_tokens`.
- **Preferences**: Stored on `public.profiles`, so toggles apply across all of a user's devices.

---

## 4. Go Backend Architecture

| File | Responsibility |
| --- | --- |
| `backend/internal/config/config.go` | Reads `FCM_SERVICE_ACCOUNT_JSON` and `PUSH_WEBHOOK_SECRET`; logs booleans only via `LogValue()` to prevent leaking secrets. |
| `backend/internal/push/fcm.go` | Parses raw or base64-encoded service-account JSON; signs RS256 OAuth2 JWT assertions (`firebase.messaging` scope); caches bearer access tokens in memory and refreshes 2 min before expiry; sends HTTP v1 messages (`priority: HIGH`, channel `splode_social`, `sound: default`, `8s` HTTP timeout); detects stale tokens (`404`, `UNREGISTERED`, `SENDER_ID_MISMATCH`). |
| `backend/internal/store/push_store.go` | Fetches `notify_friend_requests`, `notify_match_invites`, device tokens, actor username, and deletes stale tokens via Supabase PostgREST (`RestDelete`). |
| `backend/internal/server/push_handlers.go` | Serves `POST /internal/push/social`. Returns `503` if `PUSH_WEBHOOK_SECRET` is empty; verifies `X-Webhook-Secret` with `subtle.ConstantTimeCompare`; caps body to `64 KiB`; responds `200 OK` immediately and dispatches pushes asynchronously (`10s` timeout). |
| `backend/internal/server/social.go` | Allows `challenge.send` to offline friends whenever `s.pushSender != nil` (returns `target_offline` only when push is disabled). Uses `challengeTTL = 60s`, checks `!s.isWSOnline(ch.TargetUserID)` after broadcast to dispatch `challenge_invite` push, and exposes `replayPendingChallenge`. |
| `backend/internal/server/ws.go` | Calls `replayPendingChallenge` on WebSocket connect so tapping a match invite notification restores the incoming duel banner if unexpired. |
| `backend/cmd/server/main.go` | Initializes `push.NewFCMClient` when `FCM_SERVICE_ACCOUNT_JSON` is set and logs `"fcm push sender configured"` (logs a warning and disables push on config errors without crashing). |

### Webhook Contract (`POST /internal/push/social`)

- **Required Header**: `X-Webhook-Secret: <PUSH_WEBHOOK_SECRET>`
- **Body**: Standard Supabase Database Webhook JSON payload for `public.friendships`:
  - `INSERT` with `record.status == "pending"` → notifies `record.addressee_id` (`friend_request`).
  - `UPDATE` with `old_record.status == "pending"` and `record.status == "accepted"` → notifies `record.requester_id` (`friend_accept`).
  - All other tables/transitions return `200 OK` and are ignored.

### FCM Payload Shape

```json
{
  "message": {
    "token": "<device_token>",
    "notification": {
      "title": "New Friend Request",
      "body": "Maya sent you a friend request"
    },
    "data": {
      "type": "friend_request",
      "actor_user_id": "<uuid>"
    },
    "android": {
      "priority": "HIGH",
      "notification": {
        "channel_id": "splode_social",
        "sound": "default"
      }
    }
  }
}
```

For `challenge_invite`, `data` contains `type`, `challenge_id`, `from_user_id`, and `from_username`.

---

## 5. Android & Flutter Client

### Android Native Configuration

- `client/android/settings.gradle.kts`: Declares `com.google.gms.google-services` (`4.4.4`, `apply false`).
- `client/android/app/build.gradle.kts`: Conditionally applies `com.google.gms.google-services` only when `client/android/app/google-services.json` exists, so local/fork builds without Firebase config still compile.
- `client/android/app/src/main/AndroidManifest.xml`: Declares `POST_NOTIFICATIONS` permission, default channel `splode_social`, and default icon `@mipmap/launcher_icon`.
- `client/android/app/src/main/kotlin/com/splode/app/MainActivity.kt`: Creates the high-importance `splode_social` notification channel (`"Friends & Match Invites"`, vibration enabled) on Android O+.
- Firebase config (`google-services.json`) is compiled into Android resources at Gradle build time — nothing is needed in `client/.env` for Firebase.

### Flutter Services & UI Wiring

| File | Responsibility |
| --- | --- |
| `client/lib/data/services/push_notification_service.dart` | Android-only wrapper around `firebase_core` and `firebase_messaging`. Initializes lazily, listens to `onMessageOpenedApp` and `getInitialMessage`, requests permission, syncs tokens & `onTokenRefresh` via `upsert_device_token`, deletes token via `delete_device_token` on sign-out, and emits `PushTapEvent`s. |
| `client/lib/presentation/social/widgets/social_realtime_host.dart` | Requests permission & syncs token **after login** (on mount if already signed in, or when `currentUserProvider` transitions to a user). Routes `PushTapEvent`s: `friend_request` → `/profile/friends?tab=requests`, `friend_accept` → `/profile/friends?tab=friends`, `challenge_invite` → foreground WS reconnect. |
| `client/lib/presentation/auth/providers/auth_provider.dart` | Calls `clearCurrentToken()` via `onBeforeSignOut` before `supabase.auth.signOut()`. |
| `client/lib/presentation/settings/providers/notification_prefs_provider.dart` | Loads/saves `notify_friend_requests` and `notify_match_invites` with optimistic updates and rollback on error; calls `requestPermission()` and token sync when toggling a setting on. |
| `client/lib/presentation/settings/widgets/settings_notifications_card.dart` | Renders `Match Invites` and `Friend Requests` toggles in Settings. |
| `client/lib/presentation/social/widgets/friends_list_tab.dart` | Shows the duel invite button for both online and offline friends (hidden only when `FriendPresenceStatus.inMatch`), with softer teal styling and `"Invite to casual duel"` tooltip when offline. |
| `client/lib/presentation/social/screens/friends_screen.dart` & `client/lib/core/router/app_router.dart` | Supports `?tab=requests` / `?tab=friends` deep-link query parameters. |

> **Note on `firebase_messaging` 17.2.0:** `getToken()` and `onTokenRefresh` emit `deprecated_member_use` infos in favor of `register()` / `onRegistered` (Firebase Installation ID mode). The app intentionally stays on registration tokens because FID mode is disabled by default on Android (`firebase_messaging_installation_id_enabled`).

---

## 6. Deployment, Secrets & CI Configuration

### Environment Variables & Secrets

| Where | Name | Purpose |
| --- | --- | --- |
| **Fly.io (`backend/`)** | `FCM_SERVICE_ACCOUNT_JSON` | Single-line base64 (or raw JSON) of Firebase Admin SDK service-account key. |
| **Fly.io (`backend/`)** | `PUSH_WEBHOOK_SECRET` | Shared random secret checked against `X-Webhook-Secret`. |
| **GitHub Actions** | `GOOGLE_SERVICES_JSON_BASE64` | Single-line base64 of `client/android/app/google-services.json`, decoded in `.github/workflows/nightly.yml` before `flutter build apk --release`. |
| **Local (gitignored)** | `client/android/app/google-services.json` | Used automatically by local Gradle builds. |
| **Client `.env`** | `BACKEND_URL` | Must point to `https://splode-io-dev.fly.dev` for live push webhook + WS testing. |

### Fly.io Setup Commands (run from `backend/`)

```bash
fly secrets set FCM_SERVICE_ACCOUNT_JSON="$(base64 -i /path/to/service-account.json | tr -d '\n')"

WEBHOOK_SECRET="$(openssl rand -hex 24)"
echo "$WEBHOOK_SECRET"
fly secrets set PUSH_WEBHOOK_SECRET="$WEBHOOK_SECRET"

fly deploy
```

Because matchmaker, rooms, and presence live in memory, confirm a single machine is running with `fly status`.

### Supabase Database Webhook

Configured in **Supabase Dashboard → Integrations → Database Webhooks** (enable webhooks on first visit to install `pg_net`):

- **Name**: `friendships_push_webhook`
- **Table**: `public.friendships`
- **Events**: `Insert`, `Update`
- **Type / Method**: `HTTP Request` · `POST`
- **URL**: `https://splode-io-dev.fly.dev/internal/push/social`
- **Headers**:
  - `Content-Type: application/json`
  - `X-Webhook-Secret: <same value as PUSH_WEBHOOK_SECRET>`

### CI Build (`.github/workflows/nightly.yml`)

- The `Restore Android Keystore & Config` step decodes `GOOGLE_SERVICES_JSON_BASE64` into `client/android/app/google-services.json` before `flutter build apk --release`. If unset, CI emits a warning instead of writing an empty file.
- `analyze_and_test` and `.github/workflows/client-ci.yml` do not run Gradle, so they do not require `google-services.json`.

### Running Locally

- Without `FCM_SERVICE_ACCOUNT_JSON` / `PUSH_WEBHOOK_SECRET`: backend runs normally; `/internal/push/social` returns `503`.
- With both set locally: outbound **match invites** work directly against real Android devices; **friend request/accept** webhooks require a public URL (Fly.io, a tunnel like `ngrok`/`cloudflared`, or a manual `curl` `POST` with `X-Webhook-Secret`).

---

## 7. Verification & Tests

### Automated Tests

- **Go**:
  - `backend/internal/push/fcm_test.go` — RS256 OAuth2 token exchange, caching, FCM v1 payload, and unregistered detection.
  - `backend/internal/server/push_handlers_test.go` — webhook secret check (`401` / `200`), dispatch, and stale token pruning.
  - `backend/internal/server/social_test.go` — `TestOfflineFriendChallengeTriggersPushAndReplay` verifies `challenge.sent`, async `challenge_invite` push, and WS `challenge.incoming` replay on reconnect.
- **Flutter**:
  - `client/test/presentation/settings/settings_screen_test.dart` — Notifications card toggles without `COMING SOON` badge.
  - `client/test/presentation/social/screens/friends_screen_test.dart` — Offline friend invite button fits cleanly on `320px`.

### Manual End-to-End Checklist

1. Install a freshly built Android APK and sign in; accept notification permission.
2. Confirm an `android` row appears in `public.device_tokens`.
3. Toggle `Friend Requests` / `Match Invites` in **Profile → Settings → Notifications** and confirm `public.profiles` updates.
4. Send and accept a friend request from a second account while backgrounded/killed; verify taps open `?tab=requests` and `?tab=friends`.
5. Invite an offline friend to a casual duel; verify the push arrives and tapping it opens the app with the invite replayed within `60s`.
6. Sign out and verify the device's row is removed from `public.device_tokens`.
7. Check `fly logs` for `fcm push sender configured` and zero delivery errors.
