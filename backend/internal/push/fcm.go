package push

import (
	"bytes"
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"
)

const (
	defaultTokenURI  = "https://oauth2.googleapis.com/token"
	defaultFCMBase   = "https://fcm.googleapis.com"
	fcmScope         = "https://www.googleapis.com/auth/firebase.messaging"
	androidChannelID = "splode_social"
)

// Message represents a single notification sent to one or more devices.
type Message struct {
	Title string
	Body  string
	Data  map[string]string
}

// Sender sends push notifications to a user's registered devices.
type Sender interface {
	SendToToken(ctx context.Context, token string, msg Message) (unregistered bool, err error)
}

type serviceAccount struct {
	ProjectID   string `json:"project_id"`
	ClientEmail string `json:"client_email"`
	PrivateKey  string `json:"private_key"`
	TokenURI    string `json:"token_uri"`
}

// FCMClient sends Android/iOS pushes via FCM HTTP v1 using pure Go stdlib.
type FCMClient struct {
	projectID   string
	clientEmail string
	privateKey  *rsa.PrivateKey
	tokenURI    string
	fcmBaseURL  string
	httpClient  *http.Client

	mu          sync.Mutex
	accessToken string
	expiresAt   time.Time
}

// NewFCMClient parses raw or base64-encoded Firebase service-account JSON.
func NewFCMClient(rawOrBase64 string) (*FCMClient, error) {
	raw := strings.TrimSpace(rawOrBase64)
	if raw == "" {
		return nil, errors.New("push: empty service account json")
	}

	var decoded []byte
	if strings.HasPrefix(raw, "{") {
		decoded = []byte(raw)
	} else {
		b, err := base64.StdEncoding.DecodeString(raw)
		if err != nil {
			return nil, fmt.Errorf("push: decode base64 service account: %w", err)
		}
		decoded = b
	}

	var sa serviceAccount
	if err := json.Unmarshal(decoded, &sa); err != nil {
		return nil, fmt.Errorf("push: parse service account json: %w", err)
	}
	if sa.ProjectID == "" || sa.ClientEmail == "" || sa.PrivateKey == "" {
		return nil, errors.New("push: service account missing project_id, client_email, or private_key")
	}

	key, err := parseRSAPrivateKey(sa.PrivateKey)
	if err != nil {
		return nil, fmt.Errorf("push: parse private key: %w", err)
	}

	tokenURI := sa.TokenURI
	if tokenURI == "" {
		tokenURI = defaultTokenURI
	}

	return &FCMClient{
		projectID:   sa.ProjectID,
		clientEmail: sa.ClientEmail,
		privateKey:  key,
		tokenURI:    tokenURI,
		fcmBaseURL:  defaultFCMBase,
		httpClient:  &http.Client{Timeout: 8 * time.Second},
	}, nil
}

// SendToToken delivers msg to a single FCM registration token.
// Returns unregistered=true when FCM indicates the token is permanently invalid.
func (c *FCMClient) SendToToken(ctx context.Context, token string, msg Message) (bool, error) {
	accessToken, err := c.getAccessToken(ctx)
	if err != nil {
		return false, err
	}

	payload := map[string]any{
		"message": map[string]any{
			"token": token,
			"notification": map[string]string{
				"title": msg.Title,
				"body":  msg.Body,
			},
			"data": msg.Data,
			"android": map[string]any{
				"priority": "HIGH",
				"notification": map[string]string{
					"channel_id": androidChannelID,
					"sound":      "default",
				},
			},
		},
	}

	body, err := json.Marshal(payload)
	if err != nil {
		return false, fmt.Errorf("push: marshal fcm payload: %w", err)
	}

	endpoint := fmt.Sprintf("%s/v1/projects/%s/messages:send", c.fcmBaseURL, c.projectID)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return false, fmt.Errorf("push: build fcm request: %w", err)
	}
	req.Header.Set("Authorization", "Bearer "+accessToken)
	req.Header.Set("Content-Type", "application/json")

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return false, fmt.Errorf("push: send fcm request: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode >= 200 && resp.StatusCode < 300 {
		return false, nil
	}

	respBody, _ := io.ReadAll(io.LimitReader(resp.Body, 4096))
	if resp.StatusCode == http.StatusNotFound || isUnregisteredError(respBody) {
		return true, fmt.Errorf("push: fcm token unregistered (status %d)", resp.StatusCode)
	}
	return false, fmt.Errorf("push: fcm returned status %d: %s", resp.StatusCode, strings.TrimSpace(string(respBody)))
}

func (c *FCMClient) getAccessToken(ctx context.Context) (string, error) {
	c.mu.Lock()
	if c.accessToken != "" && time.Now().Add(2*time.Minute).Before(c.expiresAt) {
		tok := c.accessToken
		c.mu.Unlock()
		return tok, nil
	}
	c.mu.Unlock()

	assertion, err := c.buildJWTAssertion(time.Now())
	if err != nil {
		return "", err
	}

	form := url.Values{
		"grant_type": {"urn:ietf:params:oauth:grant-type:jwt-bearer"},
		"assertion":  {assertion},
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.tokenURI, strings.NewReader(form.Encode()))
	if err != nil {
		return "", fmt.Errorf("push: build oauth request: %w", err)
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("push: oauth exchange: %w", err)
	}
	defer resp.Body.Close()

	respBody, err := io.ReadAll(io.LimitReader(resp.Body, 8192))
	if err != nil {
		return "", fmt.Errorf("push: read oauth response: %w", err)
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return "", fmt.Errorf("push: oauth returned status %d: %s", resp.StatusCode, strings.TrimSpace(string(respBody)))
	}

	var tokenResp struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   int    `json:"expires_in"`
	}
	if err := json.Unmarshal(respBody, &tokenResp); err != nil {
		return "", fmt.Errorf("push: parse oauth response: %w", err)
	}
	if tokenResp.AccessToken == "" {
		return "", errors.New("push: oauth response missing access_token")
	}

	ttl := time.Duration(tokenResp.ExpiresIn) * time.Second
	if ttl <= 0 {
		ttl = time.Hour
	}

	c.mu.Lock()
	c.accessToken = tokenResp.AccessToken
	c.expiresAt = time.Now().Add(ttl)
	c.mu.Unlock()
	return tokenResp.AccessToken, nil
}

func (c *FCMClient) buildJWTAssertion(now time.Time) (string, error) {
	headerJSON := `{"alg":"RS256","typ":"JWT"}`
	claimsJSON, err := json.Marshal(map[string]any{
		"iss":   c.clientEmail,
		"scope": fcmScope,
		"aud":   c.tokenURI,
		"iat":   now.Unix(),
		"exp":   now.Add(time.Hour).Unix(),
	})
	if err != nil {
		return "", fmt.Errorf("push: marshal jwt claims: %w", err)
	}

	enc := base64.RawURLEncoding
	unsigned := enc.EncodeToString([]byte(headerJSON)) + "." + enc.EncodeToString(claimsJSON)
	sum := sha256.Sum256([]byte(unsigned))
	sig, err := rsa.SignPKCS1v15(rand.Reader, c.privateKey, crypto.SHA256, sum[:])
	if err != nil {
		return "", fmt.Errorf("push: sign jwt: %w", err)
	}
	return unsigned + "." + enc.EncodeToString(sig), nil
}

func parseRSAPrivateKey(pemStr string) (*rsa.PrivateKey, error) {
	block, _ := pem.Decode([]byte(strings.ReplaceAll(pemStr, `\n`, "\n")))
	if block == nil {
		return nil, errors.New("no PEM block found")
	}
	if key, err := x509.ParsePKCS8PrivateKey(block.Bytes); err == nil {
		rsaKey, ok := key.(*rsa.PrivateKey)
		if !ok {
			return nil, errors.New("PKCS8 key is not RSA")
		}
		return rsaKey, nil
	}
	return x509.ParsePKCS1PrivateKey(block.Bytes)
}

func isUnregisteredError(body []byte) bool {
	s := string(body)
	return strings.Contains(s, "UNREGISTERED") || strings.Contains(s, "SENDER_ID_MISMATCH")
}
