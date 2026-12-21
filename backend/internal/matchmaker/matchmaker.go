package matchmaker

import (
	"errors"
	"math"
	"sort"
	"sync"
	"time"
)

// ErrAlreadyQueued is returned when a user tries to join a queue while already waiting.
var ErrAlreadyQueued = errors.New("matchmaker: user is already queued")

// PoolKey isolates matchmaking pools by mode, board dimensions, and turn clock.
type PoolKey struct {
	Mode        string // "ranked" or "casual"
	Rows        int
	Cols        int
	TurnSeconds int
}

// Entry represents a player waiting inside a matchmaking pool.
type Entry struct {
	UserID   string
	Username string
	Rating   int
	Pool     PoolKey
	JoinedAt time.Time
}

// Match represents a pair of players matched from the same pool.
type Match struct {
	Pool    PoolKey
	PlayerA Entry
	PlayerB Entry
}

// Matchmaker manages rating-aware queue pools with expanding BP windows.
type Matchmaker struct {
	mu      sync.Mutex
	pools   map[PoolKey][]Entry
	byUser  map[string]PoolKey
	nowFunc func() time.Time
}

// New returns an initialized Matchmaker.
func New() *Matchmaker {
	return &Matchmaker{
		pools:   make(map[PoolKey][]Entry),
		byUser:  make(map[string]PoolKey),
		nowFunc: time.Now,
	}
}

// NewWithClock returns a Matchmaker using a custom clock (useful for deterministic tests).
func NewWithClock(nowFunc func() time.Time) *Matchmaker {
	if nowFunc == nil {
		nowFunc = time.Now
	}
	return &Matchmaker{
		pools:   make(map[PoolKey][]Entry),
		byUser:  make(map[string]PoolKey),
		nowFunc: nowFunc,
	}
}

// SearchWindow returns the allowed BP difference for a player who has waited d.
// Returns math.MaxInt once the wait crosses 30 seconds (match any player in pool).
func SearchWindow(d time.Duration) int {
	switch {
	case d < 5*time.Second:
		return 100
	case d < 10*time.Second:
		return 200
	case d < 20*time.Second:
		return 350
	case d < 30*time.Second:
		return 500
	default:
		return math.MaxInt
	}
}

// Enqueue adds a player to their target pool.
func (m *Matchmaker) Enqueue(userID string, rating int, pool PoolKey, username ...string) error {
	m.mu.Lock()
	defer m.mu.Unlock()

	if _, exists := m.byUser[userID]; exists {
		return ErrAlreadyQueued
	}

	name := "Player"
	if len(username) > 0 && username[0] != "" {
		name = username[0]
	}

	entry := Entry{
		UserID:   userID,
		Username: name,
		Rating:   rating,
		Pool:     pool,
		JoinedAt: m.nowFunc(),
	}
	m.pools[pool] = append(m.pools[pool], entry)
	m.byUser[userID] = pool
	return nil
}

// Cancel removes a player from their active queue pool, if present.
func (m *Matchmaker) Cancel(userID string) bool {
	m.mu.Lock()
	defer m.mu.Unlock()

	pool, exists := m.byUser[userID]
	if !exists {
		return false
	}
	delete(m.byUser, userID)

	entries := m.pools[pool]
	for i, e := range entries {
		if e.UserID == userID {
			m.pools[pool] = append(entries[:i], entries[i+1:]...)
			if len(m.pools[pool]) == 0 {
				delete(m.pools, pool)
			}
			return true
		}
	}
	return false
}

// QueueSize returns the total number of waiting players across all pools.
func (m *Matchmaker) QueueSize() int {
	m.mu.Lock()
	defer m.mu.Unlock()
	return len(m.byUser)
}

// IsQueued reports whether userID is currently waiting in a matchmaking pool.
func (m *Matchmaker) IsQueued(userID string) bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	_, exists := m.byUser[userID]
	return exists
}

// MatchOnce scans all pools and returns every valid pair found at the current time.
func (m *Matchmaker) MatchOnce() []Match {
	m.mu.Lock()
	defer m.mu.Unlock()

	now := m.nowFunc()
	matches := []Match{}

	for pool, entries := range m.pools {
		if len(entries) < 2 {
			continue
		}

		// Sort by rating so compatible neighbors sit adjacent.
		sort.Slice(entries, func(i, j int) bool {
			if entries[i].Rating != entries[j].Rating {
				return entries[i].Rating < entries[j].Rating
			}
			return entries[i].JoinedAt.Before(entries[j].JoinedAt)
		})

		matched := make([]bool, len(entries))
		remaining := make([]Entry, 0, len(entries))

		for i := range len(entries) {
			if matched[i] {
				continue
			}
			a := entries[i]
			winA := SearchWindow(now.Sub(a.JoinedAt))

			partnerIdx := -1
			for j := i + 1; j < len(entries); j++ {
				if matched[j] {
					continue
				}
				b := entries[j]
				diff := b.Rating - a.Rating
				winB := SearchWindow(now.Sub(b.JoinedAt))
				if diff <= winA && diff <= winB {
					partnerIdx = j
					break
				}
				if diff > winA {
					break
				}
			}

			if partnerIdx != -1 {
				b := entries[partnerIdx]
				matched[i] = true
				matched[partnerIdx] = true
				delete(m.byUser, a.UserID)
				delete(m.byUser, b.UserID)
				matches = append(matches, Match{
					Pool:    pool,
					PlayerA: a,
					PlayerB: b,
				})
				continue
			}
			remaining = append(remaining, a)
		}

		if len(remaining) == 0 {
			delete(m.pools, pool)
		} else {
			m.pools[pool] = remaining
		}
	}

	return matches
}
