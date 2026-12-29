package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/Jagadeeswaran27/splode.io/backend/internal/config"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/matchmaker"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/push"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/room"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/server"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/store"
	"github.com/Jagadeeswaran27/splode.io/backend/internal/supabase"
)

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, nil))

	if err := run(logger); err != nil {
		logger.Error("server exited with error", "err", err)
		os.Exit(1)
	}
}

func run(logger *slog.Logger) error {
	cfg, err := config.Load()
	if err != nil {
		return err
	}

	sb, err := supabase.NewClient(supabase.Config{
		URL:       cfg.SupabaseURL,
		SecretKey: cfg.SupabaseSecretKey,
	})
	if err != nil {
		return err
	}
	logger.Info("supabase client configured", "url", cfg.SupabaseURL)

	if cfg.EnableDocs {
		logger.Info("openapi docs enabled", "docs_path", "/docs", "spec_path", "/openapi.yaml")
	}

	matchStore := store.NewSupabaseStore(sb)
	pushStore := store.NewPushStore(sb)
	mm := matchmaker.New()
	rooms := room.NewManager(matchStore)

	var pushSender push.Sender
	if cfg.FCMServiceAccountJSON != "" {
		fcmClient, err := push.NewFCMClient(cfg.FCMServiceAccountJSON)
		if err != nil {
			logger.Warn("fcm push client disabled due to config error", "err", err)
		} else {
			pushSender = fcmClient
			logger.Info("fcm push sender configured")
		}
	}

	app := server.NewServer(sb, server.Options{
		Logger:            logger,
		EnableDocs:        cfg.EnableDocs,
		Matchmaker:        mm,
		Rooms:             rooms,
		Store:             matchStore,
		PushSender:        pushSender,
		PushStore:         pushStore,
		PushWebhookSecret: cfg.PushWebhookSecret,
	})

	srv := &http.Server{
		Addr:              ":" + cfg.Port,
		Handler:           app.Handler(),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       10 * time.Second,
		WriteTimeout:      10 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	// Listen for Ctrl+C (SIGINT) and container stop (SIGTERM).
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	// Background matchmaker ticker pairs waiting players as BP windows expand.
	go app.RunMatchmaker(ctx)

	errCh := make(chan error, 1)
	go func() {
		logger.Info("server starting", "addr", srv.Addr)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
	}()

	select {
	case err := <-errCh:
		return err
	case <-ctx.Done():
		logger.Info("shutting down gracefully")
	}

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	if err := srv.Shutdown(shutdownCtx); err != nil {
		return err
	}
	return nil
}
