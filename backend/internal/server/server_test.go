package server_test

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/server"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

type fakeSupabase struct {
	healthErr error
	user      *supabase.User
	userErr   error
}

func (f *fakeSupabase) HealthCheck(ctx context.Context) error {
	return f.healthErr
}

func (f *fakeSupabase) GetUser(ctx context.Context, accessToken string) (*supabase.User, error) {
	if f.userErr != nil {
		return nil, f.userErr
	}
	return f.user, nil
}

func testOptions(enableDocs bool) server.Options {
	return server.Options{
		Logger:     slog.New(slog.DiscardHandler),
		EnableDocs: enableDocs,
	}
}

func TestHealthEndpoint(t *testing.T) {
	t.Parallel()
	handler := server.New(&fakeSupabase{}, testOptions(false))

	t.Run("GET /healthz returns ok with nosniff header", func(t *testing.T) {
		t.Parallel()
		req := httptest.NewRequest(http.MethodGet, "/healthz", nil)
		rec := httptest.NewRecorder()

		handler.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected status %d, got %d", http.StatusOK, rec.Code)
		}
		if ct := rec.Header().Get("Content-Type"); ct != "application/json" {
			t.Fatalf("expected Content-Type application/json, got %q", ct)
		}
		if got := rec.Header().Get("X-Content-Type-Options"); got != "nosniff" {
			t.Fatalf("expected X-Content-Type-Options nosniff, got %q", got)
		}

		var body map[string]string
		if err := json.NewDecoder(rec.Body).Decode(&body); err != nil {
			t.Fatalf("failed to decode JSON body: %v", err)
		}
		if body["status"] != "ok" {
			t.Fatalf("expected status ok, got %q", body["status"])
		}
	})

	t.Run("POST /healthz returns 405", func(t *testing.T) {
		t.Parallel()
		req := httptest.NewRequest(http.MethodPost, "/healthz", nil)
		rec := httptest.NewRecorder()

		handler.ServeHTTP(rec, req)

		if rec.Code != http.StatusMethodNotAllowed {
			t.Fatalf("expected status %d, got %d", http.StatusMethodNotAllowed, rec.Code)
		}
	})
}

func TestReadyEndpoint(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name       string
		sb         server.SupabaseClient
		wantStatus int
	}{
		{
			name:       "returns 503 when supabase is nil",
			sb:         nil,
			wantStatus: http.StatusServiceUnavailable,
		},
		{
			name:       "returns 200 when supabase is healthy",
			sb:         &fakeSupabase{},
			wantStatus: http.StatusOK,
		},
		{
			name:       "returns 503 when supabase is unreachable",
			sb:         &fakeSupabase{healthErr: errors.New("connection refused")},
			wantStatus: http.StatusServiceUnavailable,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			handler := server.New(tt.sb, testOptions(false))
			req := httptest.NewRequest(http.MethodGet, "/readyz", nil)
			rec := httptest.NewRecorder()

			handler.ServeHTTP(rec, req)

			if rec.Code != tt.wantStatus {
				t.Fatalf("expected status %d, got %d", tt.wantStatus, rec.Code)
			}
		})
	}
}

func TestMeEndpoint(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name       string
		sb         server.SupabaseClient
		authHeader string
		wantStatus int
	}{
		{
			name:       "returns 503 when supabase is nil",
			sb:         nil,
			authHeader: "Bearer valid-token",
			wantStatus: http.StatusServiceUnavailable,
		},
		{
			name:       "returns 401 when Authorization header is missing",
			sb:         &fakeSupabase{},
			authHeader: "",
			wantStatus: http.StatusUnauthorized,
		},
		{
			name:       "returns 401 when token is rejected",
			sb:         &fakeSupabase{userErr: supabase.ErrUnauthorized},
			authHeader: "Bearer expired-token",
			wantStatus: http.StatusUnauthorized,
		},
		{
			name:       "returns 502 on upstream failure",
			sb:         &fakeSupabase{userErr: errors.New("timeout")},
			authHeader: "Bearer some-token",
			wantStatus: http.StatusBadGateway,
		},
		{
			name: "returns 200 with user info when token is valid",
			sb: &fakeSupabase{
				user: &supabase.User{
					ID:          "u-42",
					Role:        "authenticated",
					IsAnonymous: true,
				},
			},
			authHeader: "Bearer valid-token",
			wantStatus: http.StatusOK,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			handler := server.New(tt.sb, testOptions(false))
			req := httptest.NewRequest(http.MethodGet, "/me", nil)
			if tt.authHeader != "" {
				req.Header.Set("Authorization", tt.authHeader)
			}
			rec := httptest.NewRecorder()

			handler.ServeHTTP(rec, req)

			if rec.Code != tt.wantStatus {
				t.Fatalf("expected status %d, got %d", tt.wantStatus, rec.Code)
			}
			if got := rec.Header().Get("Cache-Control"); got != "no-store" {
				t.Fatalf("expected Cache-Control no-store, got %q", got)
			}
			if tt.wantStatus == http.StatusOK {
				var body map[string]any
				if err := json.NewDecoder(rec.Body).Decode(&body); err != nil {
					t.Fatalf("failed to decode JSON body: %v", err)
				}
				if body["id"] != "u-42" || body["role"] != "authenticated" || body["is_anonymous"] != true {
					t.Fatalf("unexpected body: %+v", body)
				}
			}
		})
	}
}

func TestDocsEndpoints(t *testing.T) {
	t.Parallel()

	t.Run("disabled by default returns 404", func(t *testing.T) {
		t.Parallel()
		handler := server.New(&fakeSupabase{}, testOptions(false))

		for _, path := range []string{"/docs", "/openapi.yaml"} {
			req := httptest.NewRequest(http.MethodGet, path, nil)
			rec := httptest.NewRecorder()
			handler.ServeHTTP(rec, req)
			if rec.Code != http.StatusNotFound {
				t.Fatalf("%s: expected status 404, got %d", path, rec.Code)
			}
		}
	})

	t.Run("serves OpenAPI YAML when enabled", func(t *testing.T) {
		t.Parallel()
		handler := server.New(&fakeSupabase{}, testOptions(true))
		req := httptest.NewRequest(http.MethodGet, "/openapi.yaml", nil)
		rec := httptest.NewRecorder()

		handler.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected status 200, got %d", rec.Code)
		}
		if ct := rec.Header().Get("Content-Type"); !strings.Contains(ct, "application/yaml") {
			t.Fatalf("expected application/yaml Content-Type, got %q", ct)
		}
		if !strings.Contains(rec.Body.String(), "openapi: 3.1.0") {
			t.Fatal("expected embedded OpenAPI 3.1 spec")
		}
	})

	t.Run("serves Scalar UI HTML when enabled", func(t *testing.T) {
		t.Parallel()
		handler := server.New(&fakeSupabase{}, testOptions(true))
		req := httptest.NewRequest(http.MethodGet, "/docs", nil)
		rec := httptest.NewRecorder()

		handler.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected status 200, got %d", rec.Code)
		}
		if ct := rec.Header().Get("Content-Type"); !strings.Contains(ct, "text/html") {
			t.Fatalf("expected text/html Content-Type, got %q", ct)
		}
		if !strings.Contains(rec.Body.String(), "data-url=\"/openapi.yaml\"") {
			t.Fatal("expected docs page to reference /openapi.yaml")
		}
	})
}
