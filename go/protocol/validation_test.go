package protocol

import (
	"net/url"
	"strings"
	"testing"
	"time"
)

func TestValidateSignedRequest(t *testing.T) {
	t.Parallel()

	future := time.Now().Add(time.Minute).UTC()
	tests := []struct {
		name    string
		request SignedRequest
		policy  EndpointPolicy
		valid   bool
	}{
		{
			name: "secure presigned put",
			request: SignedRequest{
				URL:       "https://storage.example.test/bucket/object?signature=opaque",
				Method:    MethodPut,
				Headers:   []Header{{Name: "x-amz-checksum-sha256", Value: "digest"}},
				ExpiresAt: future,
			},
			policy: EndpointPolicy{},
			valid:  true,
		},
		{
			name: "loopback http explicitly enabled",
			request: SignedRequest{
				URL:       "http://127.0.0.1:9000/bucket/object?signature=opaque",
				Method:    MethodGet,
				ExpiresAt: future,
			},
			policy: EndpointPolicy{AllowInsecureLoopback: true},
			valid:  true,
		},
		{
			name: "http rejected by default",
			request: SignedRequest{
				URL:       "http://127.0.0.1:9000/object",
				Method:    MethodPut,
				ExpiresAt: future,
			},
		},
		{
			name: "http non-loopback rejected even when opted in",
			request: SignedRequest{
				URL:       "http://storage.example.test/object",
				Method:    MethodPut,
				ExpiresAt: future,
			},
			policy: EndpointPolicy{AllowInsecureLoopback: true},
		},
		{
			name: "userinfo rejected",
			request: SignedRequest{
				URL:       "https://user:password@storage.example.test/object",
				Method:    MethodPut,
				ExpiresAt: future,
			},
		},
		{
			name: "fragment rejected",
			request: SignedRequest{
				URL:       "https://storage.example.test/object#fragment",
				Method:    MethodPut,
				ExpiresAt: future,
			},
		},
		{
			name: "empty fragment rejected",
			request: SignedRequest{
				URL:       "https://storage.example.test/object#",
				Method:    MethodPut,
				ExpiresAt: future,
			},
		},
		{
			name: "sensitive header rejected",
			request: SignedRequest{
				URL:       "https://storage.example.test/object",
				Method:    MethodPut,
				Headers:   []Header{{Name: "Proxy-Authorization", Value: "secret"}},
				ExpiresAt: future,
			},
		},
		{
			name: "AWS session credential rejected",
			request: SignedRequest{
				URL:       "https://storage.example.test/object",
				Method:    MethodPut,
				Headers:   []Header{{Name: "X-Amz-Security-Token", Value: "credential"}},
				ExpiresAt: future,
			},
		},
		{
			name: "header injection rejected",
			request: SignedRequest{
				URL:       "https://storage.example.test/object",
				Method:    MethodPut,
				Headers:   []Header{{Name: "x-test", Value: "ok\r\nx-injected: true"}},
				ExpiresAt: future,
			},
		},
		{
			name: "expired capability rejected",
			request: SignedRequest{
				URL:       "https://storage.example.test/object",
				Method:    MethodPut,
				ExpiresAt: time.Now().Add(-time.Second).UTC(),
			},
		},
	}

	for _, test := range tests {
		t.Run(test.name, func(t *testing.T) {
			t.Parallel()

			err := ValidateSignedRequest(test.request, test.policy, time.Now())
			if test.valid && err != nil {
				t.Fatalf("ValidateSignedRequest(): %v", err)
			}
			if !test.valid && err == nil {
				t.Fatal("ValidateSignedRequest() returned nil error")
			}
		})
	}
}

func TestValidateUploadIntent(t *testing.T) {
	t.Parallel()

	validSize := uint64(5 * 1024 * 1024)
	valid := UploadIntent{
		ClientTransferID:  "transfer-123",
		ObjectID:          "opaque-object",
		PlaintextSize:     &validSize,
		ContentType:       "application/octet-stream",
		Encryption:        AlgorithmAES256GCM,
		PreferredPartSize: 16 * 1024 * 1024,
		MaximumPartCount:  32,
	}
	limits := Limits{
		MaxObjectSize:      10 * 1024 * 1024,
		MaxPartCount:       64,
		MaxIdentifierBytes: 200,
	}
	if err := ValidateUploadIntent(valid, limits); err != nil {
		t.Fatalf("ValidateUploadIntent(valid): %v", err)
	}

	tooLarge := valid
	tooLargeSize := uint64(11 * 1024 * 1024)
	tooLarge.PlaintextSize = &tooLargeSize
	if err := ValidateUploadIntent(tooLarge, limits); err == nil {
		t.Fatal("ValidateUploadIntent accepted oversized object")
	}

	tooManyParts := valid
	tooManyParts.MaximumPartCount = 65
	if err := ValidateUploadIntent(tooManyParts, limits); err == nil {
		t.Fatal("ValidateUploadIntent accepted excessive parts")
	}
}

func TestValidateEncryptionAuthorization(t *testing.T) {
	t.Parallel()

	valid := EncryptionAuthorization{
		Algorithm:  AlgorithmAES256GCM,
		Key:        make([]byte, 32),
		ContextID:  make([]byte, 16),
		ChunkSize:  64 * 1024,
		Expiration: time.Now().Add(time.Minute),
	}
	now := time.Now()
	if err := ValidateEncryptionAuthorization(valid, now); err != nil {
		t.Fatalf("ValidateEncryptionAuthorization(valid): %v", err)
	}

	invalid := valid
	invalid.Key = invalid.Key[:31]
	if err := ValidateEncryptionAuthorization(invalid, now); err == nil {
		t.Fatal("ValidateEncryptionAuthorization accepted 31-byte key")
	}

	invalid = valid
	invalid.ContextID = invalid.ContextID[:15]
	if err := ValidateEncryptionAuthorization(invalid, now); err == nil {
		t.Fatal("ValidateEncryptionAuthorization accepted 15-byte context")
	}

	invalid = valid
	invalid.ChunkSize = 1024*1024 + 1
	if err := ValidateEncryptionAuthorization(invalid, now); err == nil {
		t.Fatal("ValidateEncryptionAuthorization accepted oversized chunk")
	}

	invalid = valid
	invalid.Expiration = now.Add(-time.Second)
	if err := ValidateEncryptionAuthorization(invalid, now); err == nil {
		t.Fatal("ValidateEncryptionAuthorization accepted expired key material")
	}
}

func TestValidatePartManifest(t *testing.T) {
	t.Parallel()

	valid := []UploadedPart{
		{PartNumber: 1, ETag: `"etag-1"`, Size: 5 * 1024 * 1024},
		{PartNumber: 2, ETag: `"etag-2"`, Size: 10},
	}
	limits := Limits{
		MaxObjectSize: 6 * 1024 * 1024,
		MaxPartCount:  10000,
	}
	if err := ValidatePartManifest(valid, limits); err != nil {
		t.Fatalf("ValidatePartManifest(valid): %v", err)
	}

	unsorted := []UploadedPart{valid[1], valid[0]}
	if err := ValidatePartManifest(unsorted, limits); err == nil {
		t.Fatal("ValidatePartManifest accepted unsorted parts")
	}

	duplicate := append([]UploadedPart{}, valid...)
	duplicate[1].PartNumber = 1
	if err := ValidatePartManifest(duplicate, limits); err == nil {
		t.Fatal("ValidatePartManifest accepted duplicate part")
	}

	invalidETag := append([]UploadedPart{}, valid...)
	invalidETag[1].ETag = ""
	if err := ValidatePartManifest(invalidETag, limits); err == nil {
		t.Fatal("ValidatePartManifest accepted empty ETag")
	}

	oversizedPart := append([]UploadedPart{}, valid...)
	oversizedPart[0].Size = maximumS3PartSize + 1
	if err := ValidatePartManifest(oversizedPart, limits); err == nil {
		t.Fatal("ValidatePartManifest accepted an oversized part")
	}

	oversizedObject := append([]UploadedPart{}, valid...)
	oversizedObject[1].Size = 2 * 1024 * 1024
	if err := ValidatePartManifest(oversizedObject, limits); err == nil {
		t.Fatal("ValidatePartManifest accepted an oversized object")
	}

	undersizedNonFinal := append([]UploadedPart{}, valid...)
	undersizedNonFinal[0].Size = 5*1024*1024 - 1
	if err := ValidatePartManifest(undersizedNonFinal, limits); err == nil {
		t.Fatal("ValidatePartManifest accepted an undersized non-final part")
	}

	emptyPart := append([]UploadedPart{}, valid...)
	emptyPart[1].Size = 0
	if err := ValidatePartManifest(emptyPart, limits); err == nil {
		t.Fatal("ValidatePartManifest accepted an empty final part")
	}
}

func TestValidationErrorFields(t *testing.T) {
	t.Parallel()

	err := ValidateSignedRequest(
		SignedRequest{
			URL:       "https://storage.example.test/object",
			Method:    MethodGet,
			ExpiresAt: time.Now().Add(-time.Minute),
		},
		EndpointPolicy{},
		time.Now(),
	)
	validation, ok := err.(*ValidationError)
	if !ok {
		t.Fatalf("error type = %T, want *ValidationError", err)
	}
	if validation.Field != "expires_at" {
		t.Fatalf("validation field = %q, want expires_at", validation.Field)
	}
	if strings.TrimSpace(validation.Rule) == "" {
		t.Fatal("validation rule is empty")
	}
}

func TestParseOpaqueURLDoesNotRewrite(t *testing.T) {
	t.Parallel()

	raw := "https://storage.example.test/a%2Fb/object?X-Amz-Signature=a%2Bb"
	parsed, err := url.Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	if parsed.String() != raw {
		t.Fatalf("url.Parse().String() = %q, want original %q", parsed.String(), raw)
	}
}
