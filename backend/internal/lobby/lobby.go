package lobby

import (
	"crypto/rand"
	"errors"
	"fmt"
	"math/big"
	"slices"
	"strings"
	"sync"
	"time"
)

// Custom room constraints and defaults.
const (
	MinPlayers             = 2
	MaxPlayers             = 4
	DefaultTTL             = 30 * time.Minute
	DefaultDisconnectGrace = 30 * time.Second
	CodeLength             = 5
)

// PlayerColors matches the client's 4-player SplodeColors palette.
var PlayerColors = []string{
	"#D4A44C", // Gold / Amber
	"#F5F0E8", // Cream
	"#14B8A6", // Teal
	"#F43F5E", // Rose / Danger
}

// Sentinel errors returned by Manager operations.
var (
	ErrLobbyNotFound    = errors.New("lobby: room not found")
	ErrLobbyFull        = errors.New("lobby: room is full")
	ErrAlreadyInLobby   = errors.New("lobby: player already in a room")
	ErrNotInLobby       = errors.New("lobby: player is not in a room")
	ErrNotHost          = errors.New("lobby: only the host can start the game")
	ErrNotEnoughPlayers = errors.New("lobby: at least 2 players are required to start")
	ErrInvalidConfig    = errors.New("lobby: invalid room configuration")
	ErrInvalidCode      = errors.New("lobby: room code must be 5 digits")
	ErrCodeGeneration   = errors.New("lobby: failed to allocate unique room code")
)

// Player describes a seated user inside a pre-game custom room lobby.
type Player struct {
	UserID    string `json:"user_id"`
	Username  string `json:"username"`
	SeatIndex int    `json:"seat_index"`
	Color     string `json:"color"`
	Rating    int    `json:"rating"`
	IsHost    bool   `json:"is_host"`
}

// Config configures a new custom room lobby. All custom rooms are always unranked ("casual").
type Config struct {
	MaxPlayers  int `json:"max_players"`
	Rows        int `json:"rows"`
	Cols        int `json:"cols"`
	TurnSeconds int `json:"turn_seconds"`
}

// Snapshot is the JSON-serializable view of a lobby sent over WebSocket/REST.
type Snapshot struct {
	Code        string   `json:"code"`
	HostID      string   `json:"host_id"`
	Mode        string   `json:"mode"` // Always "casual" (unranked)
	MaxPlayers  int      `json:"max_players"`
	Rows        int      `json:"rows"`
	Cols        int      `json:"cols"`
	TurnSeconds int      `json:"turn_seconds"`
	Players     []Player `json:"players"`
	CreatedAtMS int64    `json:"created_at_ms"`
	ExpiresAtMS int64    `json:"expires_at_ms"`
}

// SweepResult reports lobbies closed or updated during expiry cleanup.
type SweepResult struct {
	Closed  []Snapshot
	Updated []Snapshot
}

type lobby struct {
	code           string
	hostID         string
	cfg            Config
	players        []Player
	disconnectedAt map[string]time.Time
	createdAt      time.Time
	expiresAt      time.Time
}

func (l *lobby) snapshot() Snapshot {
	players := make([]Player, len(l.players))
	for i, p := range l.players {
		p.SeatIndex = i
		p.IsHost = p.UserID == l.hostID
		players[i] = p
	}
	return Snapshot{
		Code:        l.code,
		HostID:      l.hostID,
		Mode:        "casual",
		MaxPlayers:  l.cfg.MaxPlayers,
		Rows:        l.cfg.Rows,
		Cols:        l.cfg.Cols,
		TurnSeconds: l.cfg.TurnSeconds,
		Players:     players,
		CreatedAtMS: l.createdAt.UnixMilli(),
		ExpiresAtMS: l.expiresAt.UnixMilli(),
	}
}

// Manager tracks active pre-game custom room lobbies in memory.
type Manager struct {
	mu              sync.Mutex
	byCode          map[string]*lobby
	byUser          map[string]*lobby
	ttl             time.Duration
	disconnectGrace time.Duration
	nowFunc         func() time.Time
}

// NewManager creates a lobby manager with default TTL and disconnect grace.
func NewManager() *Manager {
	return &Manager{
		byCode:          make(map[string]*lobby),
		byUser:          make(map[string]*lobby),
		ttl:             DefaultTTL,
		disconnectGrace: DefaultDisconnectGrace,
		nowFunc:         time.Now,
	}
}

// ValidateConfig enforces player count (2-4), compatible grid sizes, and turn clock limits.
func ValidateConfig(cfg Config) error {
	if cfg.MaxPlayers < MinPlayers || cfg.MaxPlayers > MaxPlayers {
		return fmt.Errorf("%w: max_players must be between %d and %d", ErrInvalidConfig, MinPlayers, MaxPlayers)
	}

	switch {
	case cfg.Rows == 6 && cfg.Cols == 4:
		if cfg.MaxPlayers > 2 {
			return fmt.Errorf("%w: 6x4 board only supports 2 players", ErrInvalidConfig)
		}
	case (cfg.Rows == 9 && cfg.Cols == 6) || (cfg.Rows == 12 && cfg.Cols == 8):
		// Valid for 2, 3, or 4 players.
	default:
		return fmt.Errorf("%w: board size must be 6x4, 9x6, or 12x8", ErrInvalidConfig)
	}

	if cfg.TurnSeconds < 5 || cfg.TurnSeconds > 300 {
		return fmt.Errorf("%w: turn_seconds must be between 5 and 300", ErrInvalidConfig)
	}
	return nil
}

// NormalizeCode trims whitespace and validates a 5-digit numeric room code.
func NormalizeCode(code string) (string, error) {
	trimmed := strings.TrimSpace(code)
	if len(trimmed) != CodeLength {
		return "", ErrInvalidCode
	}
	for i := range len(trimmed) {
		if trimmed[i] < '0' || trimmed[i] > '9' {
			return "", ErrInvalidCode
		}
	}
	return trimmed, nil
}

// Create creates a new unranked custom room lobby with a unique 5-digit code.
func (m *Manager) Create(host Player, cfg Config) (Snapshot, error) {
	if err := ValidateConfig(cfg); err != nil {
		return Snapshot{}, err
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	if _, exists := m.byUser[host.UserID]; exists {
		return Snapshot{}, ErrAlreadyInLobby
	}

	code, err := m.allocateCodeLocked()
	if err != nil {
		return Snapshot{}, err
	}

	username := strings.TrimSpace(host.Username)
	if username == "" {
		username = "Player"
	}

	now := m.nowFunc()
	l := &lobby{
		code:   code,
		hostID: host.UserID,
		cfg:    cfg,
		players: []Player{
			{
				UserID:    host.UserID,
				Username:  username,
				SeatIndex: 0,
				Color:     PlayerColors[0],
				Rating:    host.Rating,
				IsHost:    true,
			},
		},
		disconnectedAt: make(map[string]time.Time),
		createdAt:      now,
		expiresAt:      now.Add(m.ttl),
	}

	m.byCode[code] = l
	m.byUser[host.UserID] = l
	return l.snapshot(), nil
}

// Join adds a player to an existing lobby by its 5-digit room code.
func (m *Manager) Join(code string, player Player) (Snapshot, error) {
	normalized, err := NormalizeCode(code)
	if err != nil {
		return Snapshot{}, err
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	if existing, exists := m.byUser[player.UserID]; exists {
		if existing.code == normalized {
			delete(existing.disconnectedAt, player.UserID)
			return existing.snapshot(), nil
		}
		return Snapshot{}, ErrAlreadyInLobby
	}

	l, ok := m.byCode[normalized]
	if !ok {
		return Snapshot{}, ErrLobbyNotFound
	}
	if len(l.players) >= l.cfg.MaxPlayers {
		return Snapshot{}, ErrLobbyFull
	}

	username := strings.TrimSpace(player.Username)
	if username == "" {
		username = "Player"
	}

	l.players = append(l.players, Player{
		UserID:    player.UserID,
		Username:  username,
		SeatIndex: len(l.players),
		Color:     m.nextColorLocked(l),
		Rating:    player.Rating,
		IsHost:    false,
	})
	l.expiresAt = m.nowFunc().Add(m.ttl)
	m.byUser[player.UserID] = l
	return l.snapshot(), nil
}

// Leave removes a player from their current lobby. If the host leaves and other
// players remain, host authority transfers to the earliest remaining player.
func (m *Manager) Leave(userID string) (updated Snapshot, removedCode string, closed bool, ok bool) {
	m.mu.Lock()
	defer m.mu.Unlock()

	l, exists := m.byUser[userID]
	if !exists {
		return Snapshot{}, "", false, false
	}

	removedCode = l.code
	m.removePlayerLocked(l, userID)
	if len(l.players) == 0 {
		delete(m.byCode, l.code)
		return Snapshot{}, removedCode, true, true
	}
	return l.snapshot(), removedCode, false, true
}

// Start verifies host authority and minimum player count, removes the lobby
// from active tracking, and returns its final snapshot to start the match.
func (m *Manager) Start(code, requesterID string) (Snapshot, error) {
	normalized, err := NormalizeCode(code)
	if err != nil {
		return Snapshot{}, err
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	l, ok := m.byCode[normalized]
	if !ok {
		return Snapshot{}, ErrLobbyNotFound
	}
	if l.hostID != requesterID {
		return Snapshot{}, ErrNotHost
	}
	if len(l.players) < MinPlayers {
		return Snapshot{}, ErrNotEnoughPlayers
	}

	snap := l.snapshot()
	delete(m.byCode, l.code)
	for _, p := range l.players {
		delete(m.byUser, p.UserID)
	}
	return snap, nil
}

// Restore puts a started lobby back into active tracking (e.g., if DB persistence fails).
func (m *Manager) Restore(snap Snapshot) {
	m.mu.Lock()
	defer m.mu.Unlock()

	if _, exists := m.byCode[snap.Code]; exists {
		return
	}
	now := m.nowFunc()
	l := &lobby{
		code:   snap.Code,
		hostID: snap.HostID,
		cfg: Config{
			MaxPlayers:  snap.MaxPlayers,
			Rows:        snap.Rows,
			Cols:        snap.Cols,
			TurnSeconds: snap.TurnSeconds,
		},
		players:        slices.Clone(snap.Players),
		disconnectedAt: make(map[string]time.Time),
		createdAt:      time.UnixMilli(snap.CreatedAtMS),
		expiresAt:      now.Add(m.ttl),
	}
	m.byCode[l.code] = l
	for _, p := range l.players {
		m.byUser[p.UserID] = l
	}
}

// Get returns the current snapshot for a room code.
func (m *Manager) Get(code string) (Snapshot, bool) {
	normalized, err := NormalizeCode(code)
	if err != nil {
		return Snapshot{}, false
	}

	m.mu.Lock()
	defer m.mu.Unlock()
	l, ok := m.byCode[normalized]
	if !ok {
		return Snapshot{}, false
	}
	return l.snapshot(), true
}

// GetByUser returns the lobby snapshot the user currently belongs to.
func (m *Manager) GetByUser(userID string) (Snapshot, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	l, ok := m.byUser[userID]
	if !ok {
		return Snapshot{}, false
	}
	return l.snapshot(), true
}

// MarkDisconnected starts the reconnect grace clock for a player waiting in a lobby.
func (m *Manager) MarkDisconnected(userID string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	l, ok := m.byUser[userID]
	if !ok {
		return
	}
	if _, already := l.disconnectedAt[userID]; !already {
		l.disconnectedAt[userID] = m.nowFunc()
	}
}

// MarkReconnected clears any pending disconnect grace clock for a player in a lobby.
func (m *Manager) MarkReconnected(userID string) {
	m.mu.Lock()
	defer m.mu.Unlock()
	l, ok := m.byUser[userID]
	if !ok {
		return
	}
	delete(l.disconnectedAt, userID)
}

// SweepExpired closes expired lobbies and evicts players whose lobby disconnect
// grace window has elapsed.
func (m *Manager) SweepExpired() SweepResult {
	m.mu.Lock()
	defer m.mu.Unlock()

	now := m.nowFunc()
	var res SweepResult

	for code, l := range m.byCode {
		if !now.Before(l.expiresAt) {
			res.Closed = append(res.Closed, l.snapshot())
			delete(m.byCode, code)
			for _, p := range l.players {
				delete(m.byUser, p.UserID)
			}
			continue
		}

		changed := false
		for userID, droppedAt := range l.disconnectedAt {
			if now.Sub(droppedAt) >= m.disconnectGrace {
				m.removePlayerLocked(l, userID)
				changed = true
			}
		}
		if len(l.players) == 0 {
			delete(m.byCode, code)
			continue
		}
		if changed {
			res.Updated = append(res.Updated, l.snapshot())
		}
	}

	return res
}

func (m *Manager) removePlayerLocked(l *lobby, userID string) {
	delete(m.byUser, userID)
	delete(l.disconnectedAt, userID)

	idx := -1
	for i, p := range l.players {
		if p.UserID == userID {
			idx = i
			break
		}
	}
	if idx == -1 {
		return
	}
	l.players = slices.Delete(l.players, idx, idx+1)
	if l.hostID == userID && len(l.players) > 0 {
		l.hostID = l.players[0].UserID
	}
}

func (m *Manager) allocateCodeLocked() (string, error) {
	const maxAttempts = 64
	limit := big.NewInt(100000)
	for range maxAttempts {
		n, err := rand.Int(rand.Reader, limit)
		if err != nil {
			return "", fmt.Errorf("%w: %w", ErrCodeGeneration, err)
		}
		code := fmt.Sprintf("%05d", n.Int64())
		if _, exists := m.byCode[code]; !exists {
			return code, nil
		}
	}
	return "", ErrCodeGeneration
}

func (m *Manager) nextColorLocked(l *lobby) string {
	used := make(map[string]struct{}, len(l.players))
	for _, p := range l.players {
		used[p.Color] = struct{}{}
	}
	for _, c := range PlayerColors {
		if _, exists := used[c]; !exists {
			return c
		}
	}
	return PlayerColors[len(l.players)%len(PlayerColors)]
}
