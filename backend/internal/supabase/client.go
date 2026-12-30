package supabase

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"time"
)

const (
	maxResponseBytes = 1 << 20  // 1 MiB cap for JSON responses from Supabase
	maxDrainBytes    = 64 << 10 // 64 KiB cap when draining bodies for connection reuse
)

// ErrUnauthorized is returned when Supabase rejects a user access token.
var ErrUnauthorized = errors.New("supabase: unauthorized")

// Config holds the credentials needed to talk to a Supabase project.
//
// SecretKey must be a server-only secret key (sb_secret_...) and must never be
// sent to clients, logged, or placed in the Authorization Bearer header.
type Config struct {
	URL        string
	SecretKey  string
	HTTPClient *http.Client
}

// User represents the authenticated user returned by Supabase Auth (/auth/v1/user).
//
// Security: Never use UserMetadata for authorization decisions because users
// can modify it. Use ID, Role, or AppMetadata instead.
type User struct {
	ID           string         `json:"id"`
	Email        string         `json:"email"`
	Role         string         `json:"role"`
	IsAnonymous  bool           `json:"is_anonymous"`
	AppMetadata  map[string]any `json:"app_metadata"`
	UserMetadata map[string]any `json:"user_metadata"`
}

// Profile holds the authoritative player rating fields stored in public.profiles.
type Profile struct {
	ID          string `json:"id"`
	Username    string `json:"username"`
	IsGuest     bool   `json:"is_guest"`
	BlastPoints int    `json:"blast_points"`
}

// RestGetRequest describes a PostgREST GET query.
// When UserAccessToken is non-empty it is forwarded as the Bearer token so RLS applies.
type RestGetRequest struct {
	Table           string
	Query           url.Values
	UserAccessToken string
}

// RestPostRequest describes a PostgREST POST insert.
type RestPostRequest struct {
	Table  string
	Body   any
	Prefer string
}

// Client communicates with Supabase Auth and PostgREST over standard net/http.
type Client struct {
	baseURL    string
	secretKey  string
	httpClient *http.Client
}

// NewClient validates cfg and returns a ready-to-use Supabase client.
func NewClient(cfg Config) (*Client, error) {
	baseURL := strings.TrimRight(strings.TrimSpace(cfg.URL), "/")
	if baseURL == "" {
		return nil, errors.New("supabase: URL is required")
	}
	parsed, err := url.Parse(baseURL)
	if err != nil || parsed.Host == "" {
		return nil, fmt.Errorf("supabase: invalid URL %q", baseURL)
	}
	if parsed.Scheme != "https" && parsed.Scheme != "http" {
		return nil, fmt.Errorf("supabase: unsupported URL scheme %q", parsed.Scheme)
	}

	secretKey := strings.TrimSpace(cfg.SecretKey)
	if secretKey == "" {
		return nil, errors.New("supabase: secret key is required")
	}

	httpClient := cfg.HTTPClient
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 10 * time.Second}
	}

	return &Client{
		baseURL:    baseURL,
		secretKey:  secretKey,
		httpClient: httpClient,
	}, nil
}

// HealthCheck verifies connectivity to the Supabase Auth health endpoint.
func (c *Client) HealthCheck(ctx context.Context) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.baseURL+"/auth/v1/health", nil)
	if err != nil {
		return fmt.Errorf("supabase: build health request: %w", err)
	}
	req.Header.Set("apikey", c.secretKey)

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("supabase: health request failed: %w", err)
	}
	defer resp.Body.Close()
	_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, maxDrainBytes))

	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("supabase: health check returned status %d", resp.StatusCode)
	}
	return nil
}

// GetUser validates a user JWT via Supabase Auth and returns the user record.
func (c *Client) GetUser(ctx context.Context, accessToken string) (*User, error) {
	token := strings.TrimSpace(accessToken)
	if token == "" {
		return nil, ErrUnauthorized
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.baseURL+"/auth/v1/user", nil)
	if err != nil {
		return nil, fmt.Errorf("supabase: build user request: %w", err)
	}
	req.Header.Set("apikey", c.secretKey)
	req.Header.Set("Authorization", "Bearer "+token)

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("supabase: user request failed: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden {
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, maxDrainBytes))
		return nil, ErrUnauthorized
	}
	if resp.StatusCode != http.StatusOK {
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, maxDrainBytes))
		return nil, fmt.Errorf("supabase: get user returned status %d", resp.StatusCode)
	}

	var user User
	if err := json.NewDecoder(io.LimitReader(resp.Body, maxResponseBytes)).Decode(&user); err != nil {
		return nil, fmt.Errorf("supabase: decode user: %w", err)
	}
	return &user, nil
}

// DeleteUser permanently removes a user from Supabase Auth via the Admin API.
// Cascades/anonymizes linked rows in Postgres per schema foreign keys.
func (c *Client) DeleteUser(ctx context.Context, userID string) error {
	id := strings.TrimSpace(userID)
	if id == "" {
		return errors.New("supabase: userID is required")
	}

	endpoint := c.baseURL + "/auth/v1/admin/users/" + url.PathEscape(id)
	req, err := http.NewRequestWithContext(ctx, http.MethodDelete, endpoint, nil)
	if err != nil {
		return fmt.Errorf("supabase: build delete user request: %w", err)
	}
	req.Header.Set("apikey", c.secretKey)
	req.Header.Set("Accept", "application/json")

	return c.doJSON(req, nil, "delete auth user")
}

// GetProfile fetches a player's authoritative profile row using the server secret key.
func (c *Client) GetProfile(ctx context.Context, userID string) (*Profile, error) {
	id := strings.TrimSpace(userID)
	if id == "" {
		return nil, errors.New("supabase: userID is required")
	}

	var rows []Profile
	err := c.RestGet(
		ctx,
		RestGetRequest{
			Table: "profiles",
			Query: url.Values{
				"select": []string{"id,username,is_guest,blast_points"},
				"id":     []string{"eq." + id},
				"limit":  []string{"1"},
			},
		},
		&rows,
	)
	if err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return nil, fmt.Errorf("supabase: profile %q not found", id)
	}
	return &rows[0], nil
}

// RestGet queries a PostgREST table endpoint and JSON-decodes the response into dest.
func (c *Client) RestGet(ctx context.Context, queryReq RestGetRequest, dest any) error {
	cleanTable, err := validateIdentifier("table", queryReq.Table)
	if err != nil {
		return err
	}

	endpoint := c.baseURL + "/rest/v1/" + url.PathEscape(cleanTable)
	if len(queryReq.Query) > 0 {
		endpoint += "?" + queryReq.Query.Encode()
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return fmt.Errorf("supabase: build rest request: %w", err)
	}
	req.Header.Set("apikey", c.secretKey)
	req.Header.Set("Accept", "application/json")
	if token := strings.TrimSpace(queryReq.UserAccessToken); token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("supabase: rest request failed: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden {
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, maxDrainBytes))
		return ErrUnauthorized
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, maxDrainBytes))
		return fmt.Errorf("supabase: rest get %q returned status %d", cleanTable, resp.StatusCode)
	}

	if err := json.NewDecoder(io.LimitReader(resp.Body, maxResponseBytes)).Decode(dest); err != nil {
		return fmt.Errorf("supabase: decode rest response: %w", err)
	}
	return nil
}

// RestPost inserts JSON rows into a PostgREST table using the server secret key.
// If dest is non-nil, the response body is decoded into it (pair with Prefer: return=representation).
func (c *Client) RestPost(ctx context.Context, postReq RestPostRequest, dest any) error {
	cleanTable, err := validateIdentifier("table", postReq.Table)
	if err != nil {
		return err
	}

	payload, err := json.Marshal(postReq.Body)
	if err != nil {
		return fmt.Errorf("supabase: marshal rest body: %w", err)
	}

	endpoint := c.baseURL + "/rest/v1/" + url.PathEscape(cleanTable)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(payload))
	if err != nil {
		return fmt.Errorf("supabase: build rest post: %w", err)
	}
	req.Header.Set("apikey", c.secretKey)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	if postReq.Prefer != "" {
		req.Header.Set("Prefer", postReq.Prefer)
	}

	return c.doJSON(req, dest, "rest post "+cleanTable)
}

// RestPatch updates matching rows on a PostgREST table endpoint.
func (c *Client) RestPatch(ctx context.Context, table string, query url.Values, body any) error {
	cleanTable, err := validateIdentifier("table", table)
	if err != nil {
		return err
	}

	payload, err := json.Marshal(body)
	if err != nil {
		return fmt.Errorf("supabase: marshal patch body: %w", err)
	}

	endpoint := c.baseURL + "/rest/v1/" + url.PathEscape(cleanTable)
	if encoded := query.Encode(); encoded != "" {
		endpoint += "?" + encoded
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPatch, endpoint, bytes.NewReader(payload))
	if err != nil {
		return fmt.Errorf("supabase: build rest patch: %w", err)
	}
	req.Header.Set("apikey", c.secretKey)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")

	return c.doJSON(req, nil, "rest patch "+cleanTable)
}

// RestDelete deletes matching rows from a PostgREST table endpoint.
func (c *Client) RestDelete(ctx context.Context, table string, query url.Values) error {
	cleanTable, err := validateIdentifier("table", table)
	if err != nil {
		return err
	}

	endpoint := c.baseURL + "/rest/v1/" + url.PathEscape(cleanTable)
	if encoded := query.Encode(); encoded != "" {
		endpoint += "?" + encoded
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodDelete, endpoint, nil)
	if err != nil {
		return fmt.Errorf("supabase: build rest delete: %w", err)
	}
	req.Header.Set("apikey", c.secretKey)
	req.Header.Set("Accept", "application/json")

	return c.doJSON(req, nil, "rest delete "+cleanTable)
}

// CallRPC invokes a Postgres function exposed at /rest/v1/rpc/<fnName>.
func (c *Client) CallRPC(ctx context.Context, fnName string, params any, dest any) error {
	cleanFn, err := validateIdentifier("rpc function", fnName)
	if err != nil {
		return err
	}

	payload, err := json.Marshal(params)
	if err != nil {
		return fmt.Errorf("supabase: marshal rpc params: %w", err)
	}

	endpoint := c.baseURL + "/rest/v1/rpc/" + url.PathEscape(cleanFn)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(payload))
	if err != nil {
		return fmt.Errorf("supabase: build rpc request: %w", err)
	}
	req.Header.Set("apikey", c.secretKey)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")

	return c.doJSON(req, dest, "rpc "+cleanFn)
}

func (c *Client) doJSON(req *http.Request, dest any, op string) error {
	resp, err := c.httpClient.Do(req)
	if err != nil {
		return fmt.Errorf("supabase: %s request failed: %w", op, err)
	}
	defer resp.Body.Close()

	if resp.StatusCode == http.StatusUnauthorized || resp.StatusCode == http.StatusForbidden {
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, maxDrainBytes))
		return ErrUnauthorized
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		bodySnippet, _ := io.ReadAll(io.LimitReader(resp.Body, maxDrainBytes))
		return fmt.Errorf("supabase: %s returned status %d: %s", op, resp.StatusCode, strings.TrimSpace(string(bodySnippet)))
	}

	if dest == nil || resp.StatusCode == http.StatusNoContent {
		_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, maxDrainBytes))
		return nil
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, maxResponseBytes)).Decode(dest); err != nil {
		return fmt.Errorf("supabase: decode %s response: %w", op, err)
	}
	return nil
}

func validateIdentifier(kind, name string) (string, error) {
	clean := strings.Trim(strings.TrimSpace(name), "/")
	if clean == "" || strings.Contains(clean, "/") {
		return "", fmt.Errorf("supabase: invalid %s name %q", kind, name)
	}
	return clean, nil
}
