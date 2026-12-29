package config

import (
	"bufio"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"strconv"
	"strings"
)

// Config holds runtime configuration loaded from environment variables.
type Config struct {
	Port                  string
	SupabaseURL           string
	SupabaseSecretKey     string
	EnableDocs            bool
	FCMServiceAccountJSON string
	PushWebhookSecret     string
}

// LogValue implements slog.LogValuer to prevent leaking secrets in structured logs.
func (c Config) LogValue() slog.Value {
	return slog.GroupValue(
		slog.String("port", c.Port),
		slog.String("supabase_url", c.SupabaseURL),
		slog.String("supabase_secret_key", "[REDACTED]"),
		slog.Bool("enable_docs", c.EnableDocs),
		slog.Bool("fcm_configured", c.FCMServiceAccountJSON != ""),
		slog.Bool("push_webhook_secret_set", c.PushWebhookSecret != ""),
	)
}

// Load optionally loads variables from a local ".env" file (without overriding
// already-set process environment variables) and validates required fields.
func Load() (Config, error) {
	if err := loadDotEnv(".env"); err != nil {
		return Config{}, err
	}

	port := strings.TrimSpace(os.Getenv("PORT"))
	if port == "" {
		port = "8080"
	}

	supabaseURL := strings.TrimRight(strings.TrimSpace(os.Getenv("SUPABASE_URL")), "/")
	if supabaseURL == "" {
		return Config{}, errors.New("SUPABASE_URL is required")
	}

	supabaseSecretKey := strings.TrimSpace(os.Getenv("SUPABASE_SECRET_KEY"))
	if supabaseSecretKey == "" {
		return Config{}, errors.New("SUPABASE_SECRET_KEY is required")
	}

	enableDocs := false
	if raw := strings.TrimSpace(os.Getenv("ENABLE_DOCS")); raw != "" {
		parsed, err := strconv.ParseBool(raw)
		if err != nil {
			return Config{}, fmt.Errorf("invalid ENABLE_DOCS value %q: %w", raw, err)
		}
		enableDocs = parsed
	}

	return Config{
		Port:                  port,
		SupabaseURL:           supabaseURL,
		SupabaseSecretKey:     supabaseSecretKey,
		EnableDocs:            enableDocs,
		FCMServiceAccountJSON: strings.TrimSpace(os.Getenv("FCM_SERVICE_ACCOUNT_JSON")),
		PushWebhookSecret:     strings.TrimSpace(os.Getenv("PUSH_WEBHOOK_SECRET")),
	}, nil
}

func loadDotEnv(path string) error {
	f, err := os.Open(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil
		}
		return fmt.Errorf("open %s: %w", path, err)
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	lineNum := 0
	for scanner.Scan() {
		lineNum++
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		line = strings.TrimSpace(strings.TrimPrefix(line, "export "))

		key, val, ok := strings.Cut(line, "=")
		if !ok {
			return fmt.Errorf("%s:%d: invalid entry (expected KEY=VALUE)", path, lineNum)
		}
		key = strings.TrimSpace(key)
		if key == "" {
			return fmt.Errorf("%s:%d: empty key", path, lineNum)
		}
		val = stripMatchingQuotes(strings.TrimSpace(val))

		// Preserve variables already set in the process environment.
		if _, exists := os.LookupEnv(key); exists {
			continue
		}
		if err := os.Setenv(key, val); err != nil {
			return fmt.Errorf("%s:%d: set %s: %w", path, lineNum, key, err)
		}
	}

	if err := scanner.Err(); err != nil {
		return fmt.Errorf("read %s: %w", path, err)
	}
	return nil
}

func stripMatchingQuotes(s string) string {
	if len(s) >= 2 {
		if (s[0] == '"' && s[len(s)-1] == '"') || (s[0] == '\'' && s[len(s)-1] == '\'') {
			return s[1 : len(s)-1]
		}
	}
	return s
}
