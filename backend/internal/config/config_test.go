package config_test

import (
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/config"
)

func TestLoad(t *testing.T) {
	t.Run("loads required fields with default port", func(t *testing.T) {
		t.Chdir(t.TempDir())
		t.Setenv("PORT", "")
		t.Setenv("ENABLE_DOCS", "")
		t.Setenv("SUPABASE_URL", "https://example.supabase.co/")
		t.Setenv("SUPABASE_SECRET_KEY", "sb_secret_test")

		cfg, err := config.Load()
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if cfg.Port != "8080" {
			t.Fatalf("expected default port 8080, got %q", cfg.Port)
		}
		if cfg.EnableDocs {
			t.Fatal("expected EnableDocs to default to false")
		}
		if cfg.SupabaseURL != "https://example.supabase.co" {
			t.Fatalf("expected trailing slash trimmed, got %q", cfg.SupabaseURL)
		}
		if cfg.SupabaseSecretKey != "sb_secret_test" {
			t.Fatalf("expected secret key to match, got %q", cfg.SupabaseSecretKey)
		}
	})

	t.Run("respects custom port", func(t *testing.T) {
		t.Chdir(t.TempDir())
		t.Setenv("PORT", "9090")
		t.Setenv("SUPABASE_URL", "https://example.supabase.co")
		t.Setenv("SUPABASE_SECRET_KEY", "sb_secret_test")

		cfg, err := config.Load()
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if cfg.Port != "9090" {
			t.Fatalf("expected port 9090, got %q", cfg.Port)
		}
	})

	t.Run("fails when SUPABASE_URL missing", func(t *testing.T) {
		t.Chdir(t.TempDir())
		t.Setenv("SUPABASE_URL", "")
		t.Setenv("SUPABASE_SECRET_KEY", "sb_secret_test")

		if _, err := config.Load(); err == nil {
			t.Fatal("expected error for missing SUPABASE_URL")
		}
	})

	t.Run("fails when SUPABASE_SECRET_KEY missing", func(t *testing.T) {
		t.Chdir(t.TempDir())
		t.Setenv("SUPABASE_URL", "https://example.supabase.co")
		t.Setenv("SUPABASE_SECRET_KEY", "")

		if _, err := config.Load(); err == nil {
			t.Fatal("expected error for missing SUPABASE_SECRET_KEY")
		}
	})

	t.Run("loads values from .env without overriding process env", func(t *testing.T) {
		dir := t.TempDir()
		t.Chdir(dir)

		// Ensure keys are completely unset (not just empty) for precedence check.
		for _, k := range []string{"PORT", "SUPABASE_URL", "SUPABASE_SECRET_KEY"} {
			if prev, ok := os.LookupEnv(k); ok {
				t.Cleanup(func() { _ = os.Setenv(k, prev) })
			} else {
				t.Cleanup(func() { _ = os.Unsetenv(k) })
			}
			_ = os.Unsetenv(k)
		}
		t.Setenv("PORT", "7070")

		content := `
# local config
PORT=9999
export SUPABASE_URL="https://dotenv.supabase.co/"
SUPABASE_SECRET_KEY='sb_secret_from_file=with=equals'
`
		if err := os.WriteFile(filepath.Join(dir, ".env"), []byte(content), 0o600); err != nil {
			t.Fatalf("write .env: %v", err)
		}

		cfg, err := config.Load()
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if cfg.Port != "7070" {
			t.Fatalf("expected process env PORT 7070 to win, got %q", cfg.Port)
		}
		if cfg.SupabaseURL != "https://dotenv.supabase.co" {
			t.Fatalf("expected SUPABASE_URL from .env, got %q", cfg.SupabaseURL)
		}
		if cfg.SupabaseSecretKey != "sb_secret_from_file=with=equals" {
			t.Fatalf("expected SUPABASE_SECRET_KEY from .env, got %q", cfg.SupabaseSecretKey)
		}
	})

	t.Run("returns error for malformed .env line", func(t *testing.T) {
		dir := t.TempDir()
		t.Chdir(dir)
		if err := os.WriteFile(filepath.Join(dir, ".env"), []byte("NOT_A_PAIR\n"), 0o600); err != nil {
			t.Fatalf("write .env: %v", err)
		}

		if _, err := config.Load(); err == nil {
			t.Fatal("expected error for malformed .env line")
		}
	})

	t.Run("parses ENABLE_DOCS and rejects invalid bool", func(t *testing.T) {
		t.Chdir(t.TempDir())
		t.Setenv("SUPABASE_URL", "https://example.supabase.co")
		t.Setenv("SUPABASE_SECRET_KEY", "sb_secret_test")
		t.Setenv("ENABLE_DOCS", "true")

		cfg, err := config.Load()
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if !cfg.EnableDocs {
			t.Fatal("expected EnableDocs to be true")
		}

		t.Setenv("ENABLE_DOCS", "not-a-bool")
		if _, err := config.Load(); err == nil {
			t.Fatal("expected error for invalid ENABLE_DOCS value")
		}
	})
}

func TestConfigLogValueRedactsSecret(t *testing.T) {
	cfg := config.Config{
		Port:              "8080",
		SupabaseURL:       "https://example.supabase.co",
		SupabaseSecretKey: "sb_secret_super_sensitive",
	}

	val := cfg.LogValue().String()
	if strings.Contains(val, "sb_secret_super_sensitive") {
		t.Fatalf("expected secret key to be redacted, got %q", val)
	}
	if !strings.Contains(val, "[REDACTED]") {
		t.Fatalf("expected [REDACTED] placeholder, got %q", val)
	}
	_ = slog.Any("config", cfg)
}
