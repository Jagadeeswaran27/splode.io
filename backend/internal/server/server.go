package server

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

// SupabaseClient defines the Supabase operations required by the HTTP server.
type SupabaseClient interface {
	HealthCheck(ctx context.Context) error
	GetUser(ctx context.Context, accessToken string) (*supabase.User, error)
}

type server struct {
	supabase SupabaseClient
	logger   *slog.Logger
}

// New returns the root HTTP handler with all routes and middleware registered.
func New(sb SupabaseClient, logger *slog.Logger) http.Handler {
	if logger == nil {
		logger = slog.Default()
	}
	s := &server{
		supabase: sb,
		logger:   logger,
	}

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", s.handleHealth)
	mux.HandleFunc("GET /readyz", s.handleReady)
	mux.HandleFunc("GET /me", s.handleMe)

	return s.logRequests(securityHeaders(mux))
}

func (s *server) handleHealth(w http.ResponseWriter, r *http.Request) {
	s.writeJSON(w, http.StatusOK, map[string]string{
		"status": "ok",
	})
}

func (s *server) handleReady(w http.ResponseWriter, r *http.Request) {
	if s.supabase == nil {
		s.writeJSON(w, http.StatusServiceUnavailable, map[string]string{
			"status":   "error",
			"supabase": "not_configured",
		})
		return
	}

	if err := s.supabase.HealthCheck(r.Context()); err != nil {
		s.logger.WarnContext(r.Context(), "supabase readiness check failed", "err", err)
		s.writeJSON(w, http.StatusServiceUnavailable, map[string]string{
			"status":   "error",
			"supabase": "unreachable",
		})
		return
	}

	s.writeJSON(w, http.StatusOK, map[string]string{
		"status":   "ok",
		"supabase": "ok",
	})
}

func (s *server) handleMe(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")

	if s.supabase == nil {
		s.writeJSON(w, http.StatusServiceUnavailable, map[string]string{
			"error": "supabase not configured",
		})
		return
	}

	token, ok := bearerToken(r.Header.Get("Authorization"))
	if !ok {
		s.writeJSON(w, http.StatusUnauthorized, map[string]string{
			"error": "missing or invalid Authorization header",
		})
		return
	}

	user, err := s.supabase.GetUser(r.Context(), token)
	if err != nil {
		if errors.Is(err, supabase.ErrUnauthorized) {
			s.writeJSON(w, http.StatusUnauthorized, map[string]string{
				"error": "unauthorized",
			})
			return
		}
		s.logger.ErrorContext(r.Context(), "supabase get user failed", "err", err)
		s.writeJSON(w, http.StatusBadGateway, map[string]string{
			"error": "failed to verify user",
		})
		return
	}

	s.writeJSON(w, http.StatusOK, map[string]any{
		"id":           user.ID,
		"role":         user.Role,
		"is_anonymous": user.IsAnonymous,
	})
}

func (s *server) writeJSON(w http.ResponseWriter, status int, v any) {
	data, err := json.Marshal(v)
	if err != nil {
		s.logger.Error("failed to marshal json response", "err", err)
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusInternalServerError)
		_, _ = w.Write([]byte(`{"error":"internal server error"}` + "\n"))
		return
	}

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	if _, err := w.Write(append(data, '\n')); err != nil {
		s.logger.Warn("failed to write http response", "err", err)
	}
}

func securityHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		next.ServeHTTP(w, r)
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (r *statusRecorder) WriteHeader(code int) {
	r.status = code
	r.ResponseWriter.WriteHeader(code)
}

func (s *server) logRequests(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		start := time.Now()
		rec := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next.ServeHTTP(rec, r)
		s.logger.InfoContext(
			r.Context(),
			"http request",
			"method", r.Method,
			"path", r.URL.Path,
			"status", rec.status,
			"duration_ms", time.Since(start).Milliseconds(),
		)
	})
}

func bearerToken(authHeader string) (string, bool) {
	scheme, token, found := strings.Cut(strings.TrimSpace(authHeader), " ")
	if !found || !strings.EqualFold(scheme, "Bearer") {
		return "", false
	}
	token = strings.TrimSpace(token)
	if token == "" {
		return "", false
	}
	return token, true
}
