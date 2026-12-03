package signing

import (
	"bytes"
	"context"
	"io"
	"net/http"
	"os"
	"testing"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/s3"

	"github.com/portsocial/s3transfer/go/integration"
	"github.com/portsocial/s3transfer/go/protocol"
)

func TestSigningAgainstProviders(t *testing.T) {
	if os.Getenv("S3TRANSFER_INTEGRATION") != "1" {
		t.Skip("set S3TRANSFER_INTEGRATION=1 to run Docker integration tests")
	}

	for _, kind := range []integration.ProviderKind{
		integration.ProviderRustFS,
		integration.ProviderLocalStack,
	} {
		t.Run(string(kind), func(t *testing.T) {
			ctx, cancel := context.WithTimeout(context.Background(), 4*time.Minute)
			defer cancel()

			provider, err := integration.StartProvider(ctx, kind)
			if err != nil {
				t.Fatalf("StartProvider(): %v", err)
			}
			t.Cleanup(func() {
				cleanupCtx, cleanupCancel := context.WithTimeout(
					context.Background(),
					30*time.Second,
				)
				defer cleanupCancel()
				if err := provider.Close(cleanupCtx); err != nil {
					t.Errorf("provider.Close(): %v", err)
				}
			})

			client, presigner, err := NewSDKClient(ClientConfig{
				Endpoint:              provider.Endpoint,
				Region:                provider.Region,
				AccessKeyID:           provider.AccessKey,
				SecretKey:             provider.SecretKey,
				UsePathStyle:          true,
				AllowInsecureLoopback: true,
			})
			if err != nil {
				t.Fatalf("NewSDKClient(): %v", err)
			}
			bucket := "s3-transfer-" + string(kind)
			if _, err := client.CreateBucket(
				ctx,
				&s3.CreateBucketInput{Bucket: aws.String(bucket)},
			); err != nil {
				t.Fatalf("CreateBucket(): %v", err)
			}

			service, err := NewService(
				client,
				presigner,
				Config{
					Bucket:            bucket,
					Lease:             10 * time.Minute,
					PartSize:          5 * 1024 * 1024,
					MaximumPartCount:  1000,
					MaximumObjectSize: 100 * 1024 * 1024,
					EndpointPolicy: protocol.EndpointPolicy{
						AllowInsecureLoopback: true,
					},
					StateStore: NewMemoryTransferStateStore(),
				},
			)
			if err != nil {
				t.Fatalf("NewService(): %v", err)
			}

			verifySinglePutGet(t, ctx, service)
			verifyMultipart(t, ctx, service)
		})
	}
}

func verifySinglePutGet(t *testing.T, ctx context.Context, service *Service) {
	t.Helper()

	emptySize := uint64(0)
	emptyAuthorization, err := service.PresignPut(
		ctx,
		"empty-object",
		&emptySize,
		"application/octet-stream",
	)
	if err != nil {
		t.Fatalf("PresignPut(empty): %v", err)
	}
	performSignedRequest(t, emptyAuthorization, []byte{})
	emptyDownload, err := service.PresignGet(ctx, "empty-object", "")
	if err != nil {
		t.Fatalf("PresignGet(empty): %v", err)
	}
	if body := performSignedRequest(t, emptyDownload, nil); len(body) != 0 {
		t.Fatalf("empty download size = %d, want 0", len(body))
	}

	fixture, err := integration.FixtureByName("50-kib")
	if err != nil {
		t.Fatalf("FixtureByName(): %v", err)
	}
	reader, err := fixture.Open()
	if err != nil {
		t.Fatalf("fixture.Open(): %v", err)
	}
	plaintext, err := io.ReadAll(reader)
	if err != nil {
		t.Fatalf("read fixture: %v", err)
	}
	size := uint64(len(plaintext))
	authorization, err := service.PresignPut(
		ctx,
		"single-object",
		&size,
		"application/octet-stream",
	)
	if err != nil {
		t.Fatalf("PresignPut(): %v", err)
	}
	performSignedRequest(t, authorization, plaintext)

	download, err := service.PresignGet(ctx, "single-object", "")
	if err != nil {
		t.Fatalf("PresignGet(): %v", err)
	}
	actual := performSignedRequest(t, download, nil)
	if !bytes.Equal(actual, plaintext) {
		t.Fatal("downloaded single object does not match fixture")
	}
}

func verifyMultipart(t *testing.T, ctx context.Context, service *Service) {
	t.Helper()

	fixture, err := integration.FixtureByName("5-mib-plus-one")
	if err != nil {
		t.Fatalf("FixtureByName(): %v", err)
	}
	reader, err := fixture.Open()
	if err != nil {
		t.Fatalf("fixture.Open(): %v", err)
	}
	plaintext, err := io.ReadAll(reader)
	if err != nil {
		t.Fatalf("read fixture: %v", err)
	}
	size := uint64(len(plaintext))
	upload, err := service.CreateMultipart(
		ctx,
		protocol.UploadIntent{
			ClientTransferID: "multipart-transfer",
			ObjectID:         "multipart-object",
			PlaintextSize:    &size,
			ContentType:      "application/octet-stream",
			Encryption:       protocol.AlgorithmNone,
		},
	)
	if err != nil {
		t.Fatalf("CreateMultipart(): %v", err)
	}
	authorizations, err := service.PresignParts(
		ctx,
		upload.ObjectID,
		upload.UploadID,
		[]uint32{1, 2},
	)
	if err != nil {
		t.Fatalf("PresignParts(): %v", err)
	}

	offset := 0
	parts := make([]protocol.UploadedPart, 0, len(authorizations))
	for index, authorization := range authorizations {
		partSize := 5 * 1024 * 1024
		if index == len(authorizations)-1 {
			partSize = len(plaintext) - offset
		}
		part := plaintext[offset : offset+partSize]
		etag := performSignedPart(t, authorization.Request, part)
		parts = append(parts, protocol.UploadedPart{
			PartNumber: authorization.PartNumber,
			ETag:       etag,
			Size:       uint64(len(part)),
		})
		offset += partSize
	}

	listed, err := service.ListParts(ctx, upload.ObjectID, upload.UploadID)
	if err != nil {
		t.Fatalf("ListParts(): %v", err)
	}
	if len(listed) != len(parts) {
		t.Fatalf("listed part count = %d, want %d", len(listed), len(parts))
	}
	if _, err := service.CompleteMultipart(
		ctx,
		upload.ObjectID,
		upload.UploadID,
		parts,
	); err != nil {
		t.Fatalf("CompleteMultipart(): %v", err)
	}
	download, err := service.PresignGet(ctx, upload.ObjectID, "")
	if err != nil {
		t.Fatalf("PresignGet(multipart): %v", err)
	}
	actual := performSignedRequest(t, download, nil)
	if !bytes.Equal(actual, plaintext) {
		t.Fatal("downloaded multipart object does not match fixture")
	}

	abortUpload, err := service.CreateMultipart(
		ctx,
		protocol.UploadIntent{
			ClientTransferID: "abort-transfer",
			ObjectID:         "aborted-object",
			Encryption:       protocol.AlgorithmNone,
		},
	)
	if err != nil {
		t.Fatalf("CreateMultipart(abort): %v", err)
	}
	if err := service.AbortMultipart(
		ctx,
		abortUpload.ObjectID,
		abortUpload.UploadID,
	); err != nil {
		t.Fatalf("AbortMultipart(): %v", err)
	}
}

func performSignedRequest(
	t *testing.T,
	authorization protocol.SignedRequest,
	body []byte,
) []byte {
	t.Helper()

	var reader io.Reader
	if body != nil {
		reader = bytes.NewReader(body)
	}
	request, err := http.NewRequest(
		authorizationMethod(authorization.Method),
		authorization.URL,
		reader,
	)
	if err != nil {
		t.Fatalf("NewRequest(): %v", err)
	}
	for _, header := range authorization.Headers {
		request.Header.Add(header.Name, header.Value)
	}
	if body != nil {
		request.ContentLength = int64(len(body))
	}
	return performRequest(t, request)
}

func performSignedPart(
	t *testing.T,
	authorization protocol.SignedRequest,
	body []byte,
) string {
	t.Helper()

	request, err := http.NewRequest(http.MethodPut, authorization.URL, bytes.NewReader(body))
	if err != nil {
		t.Fatalf("NewRequest(part): %v", err)
	}
	for _, header := range authorization.Headers {
		request.Header.Add(header.Name, header.Value)
	}
	request.ContentLength = int64(len(body))
	client := &http.Client{Timeout: 2 * time.Minute}
	response, err := client.Do(request)
	if err != nil {
		t.Fatalf("upload part: %v", err)
	}
	defer func() {
		if err := response.Body.Close(); err != nil {
			t.Errorf("close upload part response body: %v", err)
		}
	}()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		body, _ := io.ReadAll(response.Body)
		t.Fatalf("upload part status %d: %s", response.StatusCode, body)
	}
	etag := response.Header.Get("ETag")
	if etag == "" {
		t.Fatal("upload part response has no ETag")
	}
	return etag
}

func performRequest(t *testing.T, request *http.Request) []byte {
	t.Helper()

	client := &http.Client{Timeout: 2 * time.Minute}
	response, err := client.Do(request)
	if err != nil {
		t.Fatalf("%s %s: %v", request.Method, request.URL.Redacted(), err)
	}
	defer func() {
		if err := response.Body.Close(); err != nil {
			t.Errorf("close response body: %v", err)
		}
	}()
	body, err := io.ReadAll(response.Body)
	if err != nil {
		t.Fatalf("read response: %v", err)
	}
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		t.Fatalf("request status %d: %s", response.StatusCode, body)
	}
	return body
}

func authorizationMethod(method protocol.Method) string {
	if method == protocol.MethodGet {
		return http.MethodGet
	}
	return http.MethodPut
}
