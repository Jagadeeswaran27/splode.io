package supabase_test

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

func TestNewClientValidation(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name string
		cfg  supabase.Config
	}{
		{
			name: "missing URL",
			cfg:  supabase.Config{SecretKey: "sb_secret_x"},
		},
		{
			name: "invalid URL",
			cfg:  supabase.Config{URL: "not-a-url", SecretKey: "sb_secret_x"},
		},
		{
			name: "unsupported scheme",
			cfg:  supabase.Config{URL: "ftp://example.supabase.co", SecretKey: "sb_secret_x"},
		},
		{
			name: "missing secret key",
			cfg:  supabase.Config{URL: "https://example.supabase.co"},
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			t.Parallel()
			if _, err := supabase.NewClient(tt.cfg); err == nil {
				t.Fatalf("expected error for %s", tt.name)
			}
		})
	}
}

func TestHealthCheck(t *testing.T) {
	t.Parallel()

	t.Run("sends apikey header without bearer secret", func(t *testing.T) {
		t.Parallel()
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Path != "/auth/v1/health" {
				t.Errorf("expected path /auth/v1/health, got %s", r.URL.Path)
			}
			if got := r.Header.Get("apikey"); got != "sb_secret_test" {
				t.Errorf("expected apikey sb_secret_test, got %q", got)
			}
			if got := r.Header.Get("Authorization"); got != "" {
				t.Errorf("expected empty Authorization header, got %q", got)
			}
			w.WriteHeader(http.StatusOK)
		}))
		defer srv.Close()

		client, err := supabase.NewClient(supabase.Config{
			URL:        srv.URL,
			SecretKey:  "sb_secret_test",
			HTTPClient: srv.Client(),
		})
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if err := client.HealthCheck(context.Background()); err != nil {
			t.Fatalf("expected healthy, got error: %v", err)
		}
	})

	t.Run("returns error on non-200 status", func(t *testing.T) {
		t.Parallel()
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.WriteHeader(http.StatusServiceUnavailable)
		}))
		defer srv.Close()

		client, _ := supabase.NewClient(supabase.Config{
			URL:        srv.URL,
			SecretKey:  "sb_secret_test",
			HTTPClient: srv.Client(),
		})
		if err := client.HealthCheck(context.Background()); err == nil {
			t.Fatal("expected error on 503 response")
		}
	})
}

func TestGetUser(t *testing.T) {
	t.Parallel()

	t.Run("rejects empty token without request", func(t *testing.T) {
		t.Parallel()
		called := false
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			called = true
		}))
		defer srv.Close()

		client, _ := supabase.NewClient(supabase.Config{
			URL:        srv.URL,
			SecretKey:  "sb_secret_test",
			HTTPClient: srv.Client(),
		})

		_, err := client.GetUser(context.Background(), "   ")
		if !errors.Is(err, supabase.ErrUnauthorized) {
			t.Fatalf("expected ErrUnauthorized, got %v", err)
		}
		if called {
			t.Fatal("expected no HTTP request for empty token")
		}
	})

	t.Run("returns decoded user on 200", func(t *testing.T) {
		t.Parallel()
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Path != "/auth/v1/user" {
				t.Errorf("expected path /auth/v1/user, got %s", r.URL.Path)
			}
			if got := r.Header.Get("apikey"); got != "sb_secret_test" {
				t.Errorf("expected apikey sb_secret_test, got %q", got)
			}
			if got := r.Header.Get("Authorization"); got != "Bearer user-jwt" {
				t.Errorf("expected Authorization Bearer user-jwt, got %q", got)
			}
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(map[string]any{
				"id":           "user-123",
				"role":         "authenticated",
				"is_anonymous": false,
			})
		}))
		defer srv.Close()

		client, _ := supabase.NewClient(supabase.Config{
			URL:        srv.URL,
			SecretKey:  "sb_secret_test",
			HTTPClient: srv.Client(),
		})

		user, err := client.GetUser(context.Background(), "user-jwt")
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if user.ID != "user-123" || user.Role != "authenticated" || user.IsAnonymous {
			t.Fatalf("unexpected user: %+v", user)
		}
	})

	t.Run("maps 401 to ErrUnauthorized", func(t *testing.T) {
		t.Parallel()
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.WriteHeader(http.StatusUnauthorized)
		}))
		defer srv.Close()

		client, _ := supabase.NewClient(supabase.Config{
			URL:        srv.URL,
			SecretKey:  "sb_secret_test",
			HTTPClient: srv.Client(),
		})

		if _, err := client.GetUser(context.Background(), "bad-jwt"); !errors.Is(err, supabase.ErrUnauthorized) {
			t.Fatalf("expected ErrUnauthorized, got %v", err)
		}
	})
}

func TestRestGet(t *testing.T) {
	t.Parallel()

	t.Run("decodes rows with user bearer token", func(t *testing.T) {
		t.Parallel()
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Path != "/rest/v1/profiles" {
				t.Errorf("expected path /rest/v1/profiles, got %s", r.URL.Path)
			}
			if got := r.URL.Query().Get("select"); got != "id,username" {
				t.Errorf("expected select=id,username, got %q", got)
			}
			if got := r.Header.Get("apikey"); got != "sb_secret_test" {
				t.Errorf("expected apikey sb_secret_test, got %q", got)
			}
			if got := r.Header.Get("Authorization"); got != "Bearer user-jwt" {
				t.Errorf("expected Authorization Bearer user-jwt, got %q", got)
			}
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode([]map[string]string{{"id": "1", "username": "alice"}})
		}))
		defer srv.Close()

		client, _ := supabase.NewClient(supabase.Config{
			URL:        srv.URL,
			SecretKey:  "sb_secret_test",
			HTTPClient: srv.Client(),
		})

		var rows []map[string]string
		err := client.RestGet(
			context.Background(),
			supabase.RestGetRequest{
				Table:           "profiles",
				Query:           url.Values{"select": []string{"id,username"}},
				UserAccessToken: "user-jwt",
			},
			&rows,
		)
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if len(rows) != 1 || rows[0]["username"] != "alice" {
			t.Fatalf("unexpected rows: %+v", rows)
		}
	})

	t.Run("rejects invalid table names", func(t *testing.T) {
		t.Parallel()
		client, _ := supabase.NewClient(supabase.Config{
			URL:       "https://example.supabase.co",
			SecretKey: "sb_secret_test",
		})
		var rows []map[string]any
		if err := client.RestGet(context.Background(), supabase.RestGetRequest{Table: ""}, &rows); err == nil {
			t.Fatal("expected error for empty table name")
		}
		if err := client.RestGet(context.Background(), supabase.RestGetRequest{Table: "a/b"}, &rows); err == nil {
			t.Fatal("expected error for table name containing slash")
		}
	})

	t.Run("maps 401 to ErrUnauthorized", func(t *testing.T) {
		t.Parallel()
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.WriteHeader(http.StatusUnauthorized)
		}))
		defer srv.Close()

		client, _ := supabase.NewClient(supabase.Config{
			URL:        srv.URL,
			SecretKey:  "sb_secret_test",
			HTTPClient: srv.Client(),
		})
		var rows []map[string]any
		err := client.RestGet(
			context.Background(),
			supabase.RestGetRequest{Table: "profiles", UserAccessToken: "bad-jwt"},
			&rows,
		)
		if !errors.Is(err, supabase.ErrUnauthorized) {
			t.Fatalf("expected ErrUnauthorized, got %v", err)
		}
	})
}
