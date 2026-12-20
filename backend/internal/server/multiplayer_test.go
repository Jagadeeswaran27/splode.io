package server_test

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/server"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

type tokenAuthSupabase struct {
	users map[string]*supabase.User
}

func (a *tokenAuthSupabase) HealthCheck(ctx context.Context) error { return nil }

func (a *tokenAuthSupabase) GetUser(ctx context.Context, token string) (*supabase.User, error) {
	u, ok := a.users[token]
	if !ok {
		return nil, supabase.ErrUnauthorized
	}
	return u, nil
}

type fakeStore struct {
	ratings map[string]int
	created []room.Config
	results []room.Result
}

func (s *fakeStore) GetProfileRating(ctx context.Context, userID string) (int, error) {
	if r, ok := s.ratings[userID]; ok {
		return r, nil
	}
	return 1200, nil
}

func (s *fakeStore) CreateMatch(ctx context.Context, cfg room.Config) error {
	s.created = append(s.created, cfg)
	return nil
}

func (s *fakeStore) RecordMatchResult(ctx context.Context, res room.Result) error {
	s.results = append(s.results, res)
	return nil
}

func TestMultiplayerAPIFlow(t *testing.T) {
	t.Parallel()

	auth := &tokenAuthSupabase{
		users: map[string]*supabase.User{
			"tok-a": {ID: "u1", Role: "authenticated"},
			"tok-b": {ID: "u2", Role: "authenticated"},
			"tok-c": {ID: "u3", Role: "authenticated"},
		},
	}
	store := &fakeStore{
		ratings: map[string]int{"u1": 1200, "u2": 1220, "u3": 1200},
	}
	mm := matchmaker.New()
	rooms := room.NewManager(store)
	handler := server.New(auth, server.Options{
		Logger:     slog.New(slog.DiscardHandler),
		Matchmaker: mm,
		Rooms:      rooms,
		Store:      store,
	})

	doJSON := func(method, path, token string, body any) *httptest.ResponseRecorder {
		var buf bytes.Buffer
		if body != nil {
			_ = json.NewEncoder(&buf).Encode(body)
		}
		req := httptest.NewRequest(method, path, &buf)
		req.Header.Set("Authorization", "Bearer "+token)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, req)
		return rec
	}

	// Unqueued user status is idle.
	if rec := doJSON(http.MethodGet, "/v1/queue/status", "tok-a", nil); rec.Code != http.StatusOK {
		t.Fatalf("status idle: got %d", rec.Code)
	} else {
		var resp map[string]any
		_ = json.NewDecoder(rec.Body).Decode(&resp)
		if resp["status"] != "idle" {
			t.Fatalf("expected idle, got %v", resp["status"])
		}
	}

	// First player queues -> 202 queued.
	joinBody := map[string]any{"mode": "ranked", "rows": 6, "cols": 4, "turn_seconds": 30}
	if rec := doJSON(http.MethodPost, "/v1/queue/join", "tok-a", joinBody); rec.Code != http.StatusAccepted {
		t.Fatalf("player A join: expected 202, got %d (%s)", rec.Code, rec.Body.String())
	}

	// Second player queues -> 200 matched immediately.
	recMatch := doJSON(http.MethodPost, "/v1/queue/join", "tok-b", joinBody)
	if recMatch.Code != http.StatusOK {
		t.Fatalf("player B join: expected 200, got %d (%s)", recMatch.Code, recMatch.Body.String())
	}
	var matched map[string]any
	if err := json.NewDecoder(recMatch.Body).Decode(&matched); err != nil {
		t.Fatalf("decode match: %v", err)
	}
	if matched["status"] != "matched" {
		t.Fatalf("expected matched, got %v", matched["status"])
	}
	matchID, _ := matched["match_id"].(string)
	if matchID == "" {
		t.Fatal("expected non-empty match_id")
	}
	if len(store.created) != 1 {
		t.Fatalf("expected 1 persisted match start, got %d", len(store.created))
	}

	// Non-participant cannot inspect match.
	if rec := doJSON(http.MethodGet, "/v1/matches/"+matchID, "tok-c", nil); rec.Code != http.StatusForbidden {
		t.Fatalf("expected 403 for non-participant, got %d", rec.Code)
	}

	// Determine who goes first from snapshot.
	snapMap := matched["match"].(map[string]any)
	players := snapMap["players"].([]any)
	firstUser := players[0].(map[string]any)["user_id"].(string)
	firstTok := "tok-a"
	secondTok := "tok-b"
	if firstUser == "u2" {
		firstTok, secondTok = "tok-b", "tok-a"
	}

	// Valid opening move.
	recMove := doJSON(http.MethodPost, "/v1/matches/"+matchID+"/moves", firstTok, map[string]any{
		"row": 0, "col": 0, "turn_number": 0,
	})
	if recMove.Code != http.StatusOK {
		t.Fatalf("first move: expected 200, got %d (%s)", recMove.Code, recMove.Body.String())
	}

	// Stale turn_number rejected with 409.
	if rec := doJSON(http.MethodPost, "/v1/matches/"+matchID+"/moves", secondTok, map[string]any{
		"row": 1, "col": 1, "turn_number": 0,
	}); rec.Code != http.StatusConflict {
		t.Fatalf("stale move: expected 409, got %d", rec.Code)
	}

	// Second player resigns -> match ends and result is persisted.
	recResign := doJSON(http.MethodPost, "/v1/matches/"+matchID+"/resign", secondTok, nil)
	if recResign.Code != http.StatusOK {
		t.Fatalf("resign: expected 200, got %d (%s)", recResign.Code, recResign.Body.String())
	}
	if len(store.results) != 1 {
		t.Fatalf("expected 1 persisted match result, got %d", len(store.results))
	}

	// Active match is cleared after finish.
	if rec := doJSON(http.MethodGet, "/v1/matches/active", firstTok, nil); rec.Code != http.StatusNotFound {
		t.Fatalf("expected 404 after match finished, got %d", rec.Code)
	}
}
