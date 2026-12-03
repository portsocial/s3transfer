package integration

import (
	"context"
	"io"
	"net/http"
	"os"
	"testing"
	"time"
)

func TestProviderRequestDefaults(t *testing.T) {
	t.Parallel()

	tests := []struct {
		name  string
		kind  ProviderKind
		image string
		port  string
	}{
		{
			name:  "rustfs",
			kind:  ProviderRustFS,
			image: "rustfs/rustfs@sha256:69bd3c4d8d79b74723bfd68c9fbd9085155d4d4b44a5a136d87502f3075cc68c",
			port:  "9000/tcp",
		},
		{
			name:  "localstack",
			kind:  ProviderLocalStack,
			image: "localstack/localstack@sha256:3ebc37595918b8accb852f8048fef2aff047d465167edd655528065b07bc364a",
			port:  "4566/tcp",
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			t.Parallel()

			request, err := providerRequest(test.kind)
			if err != nil {
				t.Fatalf("providerRequest(%q) error: %v", test.kind, err)
			}

			if request.Image != test.image {
				t.Fatalf("image = %q, want %q", request.Image, test.image)
			}
			containsPort := false
			for _, port := range request.ExposedPorts {
				if port == test.port {
					containsPort = true
					break
				}
			}
			if !containsPort {
				t.Fatalf("exposed ports %v do not contain %q", request.ExposedPorts, test.port)
			}
			if request.WaitingFor == nil {
				t.Fatal("waiting strategy is nil")
			}
		})
	}
}

func TestProviderRequestRejectsUnknownKind(t *testing.T) {
	t.Parallel()

	_, err := providerRequest("unknown")
	if err == nil {
		t.Fatal("providerRequest returned nil error for unknown kind")
	}
}

func TestStartProviders(t *testing.T) {
	if os.Getenv("S3TRANSFER_INTEGRATION") != "1" {
		t.Skip("set S3TRANSFER_INTEGRATION=1 to run Docker integration tests")
	}

	for _, kind := range []ProviderKind{ProviderRustFS, ProviderLocalStack} {
		t.Run(string(kind), func(t *testing.T) {
			ctx, cancel := context.WithTimeout(context.Background(), 3*time.Minute)
			defer cancel()

			provider, err := StartProvider(ctx, kind)
			if err != nil {
				t.Fatalf("StartProvider(%q): %v", kind, err)
			}
			t.Cleanup(func() {
				cleanupCtx, cleanupCancel := context.WithTimeout(
					context.Background(),
					30*time.Second,
				)
				defer cleanupCancel()
				if err := provider.Close(cleanupCtx); err != nil {
					t.Errorf("Close(): %v", err)
				}
			})

			client := &http.Client{Timeout: 10 * time.Second}
			response, err := client.Get(provider.Endpoint + healthPath(kind))
			if err != nil {
				t.Fatalf("GET provider health: %v", err)
			}
			defer func() {
				if err := response.Body.Close(); err != nil {
					t.Errorf("close health response body: %v", err)
				}
			}()
			_, _ = io.Copy(io.Discard, response.Body)
			if response.StatusCode != http.StatusOK {
				t.Fatalf("health status = %d, want 200", response.StatusCode)
			}
		})
	}
}

func healthPath(kind ProviderKind) string {
	switch kind {
	case ProviderRustFS:
		return "/health"
	case ProviderLocalStack:
		return "/_localstack/health"
	default:
		return ""
	}
}
