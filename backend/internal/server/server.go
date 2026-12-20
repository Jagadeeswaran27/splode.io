package server

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/api"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

// SupabaseClient defines the Supabase operations required by the HTTP server.
type SupabaseClient interface {
	HealthCheck(ctx context.Context) error
	GetUser(ctx context.Context, accessToken string) (*supabase.User, error)
}

// Options configures optional server behavior.
type Options struct {
	Logger     *slog.Logger
	EnableDocs bool
}

type server struct {
	supabase SupabaseClient
	logger   *slog.Logger
}

type healthResponse struct {
	Status string `json:"status"`
}

type readyResponse struct {
	Status   string `json:"status"`
	Supabase string `json:"supabase"`
}

type meResponse struct {
	ID          string `json:"id"`
	Role        string `json:"role"`
	IsAnonymous bool   `json:"is_anonymous"`
}

type errorResponse struct {
	Error string `json:"error"`
}

const docsHTML = `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>Splode.io Backend API Docs</title>
  </head>
  <body>
    <script
      id="api-reference"
      data-url="/openapi.yaml"
      data-configuration='{"theme":"kepler","darkMode":true}'
    ></script>
    <script src="https://cdn.jsdelivr.net/npm/@scalar/api-reference"></script>
  </body>
</html>
`

// New returns the root HTTP handler with all routes and middleware registered.
func New(sb SupabaseClient, opts Options) http.Handler {
	logger := opts.Logger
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

	if opts.EnableDocs {
		mux.HandleFunc("GET /openapi.yaml", s.handleOpenAPISpec)
		mux.HandleFunc("GET /docs", s.handleDocsUI)
	}

	return s.logRequests(securityHeaders(mux))
}

func (s *server) handleHealth(w http.ResponseWriter, r *http.Request) {
	s.writeJSON(w, http.StatusOK, healthResponse{
		Status: "ok",
	})
}

func (s *server) handleReady(w http.ResponseWriter, r *http.Request) {
	if s.supabase == nil {
		s.writeJSON(w, http.StatusServiceUnavailable, readyResponse{
			Status:   "error",
			Supabase: "not_configured",
		})
		return
	}

	if err := s.supabase.HealthCheck(r.Context()); err != nil {
		s.logger.WarnContext(r.Context(), "supabase readiness check failed", "err", err)
		s.writeJSON(w, http.StatusServiceUnavailable, readyResponse{
			Status:   "error",
			Supabase: "unreachable",
		})
		return
	}

	s.writeJSON(w, http.StatusOK, readyResponse{
		Status:   "ok",
		Supabase: "ok",
	})
}

func (s *server) handleMe(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")

	if s.supabase == nil {
		s.writeJSON(w, http.StatusServiceUnavailable, errorResponse{
			Error: "supabase not configured",
		})
		return
	}

	token, ok := bearerToken(r.Header.Get("Authorization"))
	if !ok {
		s.writeJSON(w, http.StatusUnauthorized, errorResponse{
			Error: "missing or invalid Authorization header",
		})
		return
	}

	user, err := s.supabase.GetUser(r.Context(), token)
	if err != nil {
		if errors.Is(err, supabase.ErrUnauthorized) {
			s.writeJSON(w, http.StatusUnauthorized, errorResponse{
				Error: "unauthorized",
			})
			return
		}
		s.logger.ErrorContext(r.Context(), "supabase get user failed", "err", err)
		s.writeJSON(w, http.StatusBadGateway, errorResponse{
			Error: "failed to verify user",
		})
		return
	}

	s.writeJSON(w, http.StatusOK, meResponse{
		ID:          user.ID,
		Role:        user.Role,
		IsAnonymous: user.IsAnonymous,
	})
}

func (s *server) handleOpenAPISpec(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/yaml; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	if _, err := w.Write(api.OpenAPISpec); err != nil {
		s.logger.Warn("failed to write openapi spec", "err", err)
	}
}

func (s *server) handleDocsUI(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	if _, err := w.Write([]byte(docsHTML)); err != nil {
		s.logger.Warn("failed to write docs page", "err", err)
	}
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
