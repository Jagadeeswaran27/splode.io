package server

import (
	"context"
	"net/http"

	"github.com/coder/websocket"
)

const wsCloseAccountDeleted = websocket.StatusCode(4002)

type userDeleter interface {
	DeleteUser(ctx context.Context, userID string) error
}

func (s *Server) handleDeleteAccount(w http.ResponseWriter, r *http.Request) {
	user, ok := s.requireUser(w, r)
	if !ok {
		return
	}

	deleter, ok := s.supabase.(userDeleter)
	if !ok {
		s.writeJSON(w, http.StatusServiceUnavailable, errorResponse{
			Error: "account deletion unavailable",
		})
		return
	}

	// Block deletion while the player is actively inside an online room (e.g.
	// from another device or a stale backgrounded match).
	if _, inMatch := s.rooms.GetByUser(user.ID); inMatch {
		s.writeJSON(w, http.StatusConflict, errorResponse{
			Error: "Finish or resign your current match before deleting your account.",
		})
		return
	}

	ctx := r.Context()

	// Clean up ephemeral in-memory queue/lobby/challenge state first.
	s.matchmaker.Cancel(user.ID)
	s.leaveLobbyIfJoined(ctx, user.ID)
	s.cancelUserChallenges(ctx, user.ID)
	s.clearEmoteRateLimit(user.ID)

	if err := deleter.DeleteUser(ctx, user.ID); err != nil {
		s.logger.ErrorContext(ctx, "failed to delete user account", "user_id", user.ID, "err", err)
		s.writeJSON(w, http.StatusBadGateway, errorResponse{
			Error: "Failed to delete account. Please try again.",
		})
		return
	}

	// Kick any active WebSocket sessions cleanly after deletion succeeds.
	s.wsMu.Lock()
	activeWS := s.wsClients[user.ID]
	if activeWS != nil {
		activeWS.replaced = true
		delete(s.wsClients, user.ID)
	}
	s.wsMu.Unlock()

	if activeWS != nil {
		go func() {
			notifyCtx, cancel := context.WithTimeout(context.Background(), wsWriteTimeout)
			defer cancel()
			_ = activeWS.send(notifyCtx, "account.deleted", map[string]string{
				"code":    "account_deleted",
				"message": "Your account has been deleted.",
			})
			_ = activeWS.conn.Close(wsCloseAccountDeleted, "account deleted")
		}()
	}

	go s.notifyFriendsPresence(context.Background(), user.ID, presenceStatusOffline)

	s.writeJSON(w, http.StatusOK, map[string]string{"status": "deleted"})
}
