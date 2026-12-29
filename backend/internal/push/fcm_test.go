package push

import (
	"context"
	"crypto/rand"
	"crypto/rsa"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
)

func testServiceAccountJSON(t *testing.T, tokenURI string) string {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	der, err := x509.MarshalPKCS8PrivateKey(key)
	if err != nil {
		t.Fatalf("marshal pkcs8: %v", err)
	}
	pemBytes := pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: der})
	b, err := json.Marshal(serviceAccount{
		ProjectID:   "splode-test",
		ClientEmail: "fcm@splode-test.iam.gserviceaccount.com",
		PrivateKey:  string(pemBytes),
		TokenURI:    tokenURI,
	})
	if err != nil {
		t.Fatalf("marshal sa: %v", err)
	}
	return base64.StdEncoding.EncodeToString(b)
}

func TestFCMClientSendAndCacheToken(t *testing.T) {
	var oauthCalls atomic.Int32
	var fcmCalls atomic.Int32
	var capturedAuth string

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch r.URL.Path {
		case "/token":
			oauthCalls.Add(1)
			w.Header().Set("Content-Type", "application/json")
			_, _ = w.Write([]byte(`{"access_token":"tok-123","expires_in":3600}`))
		case "/v1/projects/splode-test/messages:send":
			count := fcmCalls.Add(1)
			capturedAuth = r.Header.Get("Authorization")
			if count == 2 {
				w.WriteHeader(http.StatusNotFound)
				_, _ = w.Write([]byte(`{"error":{"details":[{"errorCode":"UNREGISTERED"}]}}`))
				return
			}
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"name":"projects/splode-test/messages/1"}`))
		default:
			t.Fatalf("unexpected path: %s", r.URL.Path)
		}
	}))
	defer srv.Close()

	client, err := NewFCMClient(testServiceAccountJSON(t, srv.URL+"/token"))
	if err != nil {
		t.Fatalf("NewFCMClient: %v", err)
	}
	client.fcmBaseURL = srv.URL

	unreg, err := client.SendToToken(context.Background(), "dev-tok-1", Message{
		Title: "Match Invite",
		Body:  "Alex invited you",
		Data:  map[string]string{"type": "challenge_invite"},
	})
	if err != nil || unreg {
		t.Fatalf("first send got unreg=%v err=%v", unreg, err)
	}
	if !strings.EqualFold(capturedAuth, "Bearer tok-123") {
		t.Fatalf("unexpected Authorization header: %q", capturedAuth)
	}

	unreg, err = client.SendToToken(context.Background(), "dead-tok", Message{Title: "Hi"})
	if !unreg || err == nil {
		t.Fatalf("expected unregistered error, got unreg=%v err=%v", unreg, err)
	}
	if oauthCalls.Load() != 1 {
		t.Fatalf("expected cached oauth token (1 call), got %d", oauthCalls.Load())
	}
}
