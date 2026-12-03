package server

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"net"
	"net/http"
	"os"
	"testing"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/test/bufconn"

	"github.com/portsocial/s3transfer/go/encryption"
	transferpb "github.com/portsocial/s3transfer/go/gen/s3transfer/v1"
	"github.com/portsocial/s3transfer/go/integration"
	"github.com/portsocial/s3transfer/go/protocol"
	"github.com/portsocial/s3transfer/go/signing"
)

func TestGRPCBackendAgainstProviders(t *testing.T) {
	if os.Getenv("S3TRANSFER_INTEGRATION") != "1" {
		t.Skip("set S3TRANSFER_INTEGRATION=1 to run Docker integration tests")
	}

	for _, kind := range []integration.ProviderKind{
		integration.ProviderRustFS,
		integration.ProviderLocalStack,
	} {
		t.Run(string(kind), func(t *testing.T) {
			ctx, cancel := context.WithTimeout(context.Background(), 6*time.Minute)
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

			client, presigner, err := signing.NewSDKClient(signing.ClientConfig{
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
			bucket := "grpc-slice-" + string(kind)
			if _, err := client.CreateBucket(
				ctx,
				&s3.CreateBucketInput{Bucket: aws.String(bucket)},
			); err != nil {
				t.Fatalf("CreateBucket(): %v", err)
			}
			backend, err := signing.NewService(
				client,
				presigner,
				signing.Config{
					Bucket:            bucket,
					Lease:             10 * time.Minute,
					PartSize:          16 * 1024 * 1024,
					MaximumPartCount:  1000,
					MaximumObjectSize: 100 * 1024 * 1024,
					EndpointPolicy: protocol.EndpointPolicy{
						AllowInsecureLoopback: true,
					},
					StateStore: signing.NewMemoryTransferStateStore(),
				},
			)
			if err != nil {
				t.Fatalf("New signing service: %v", err)
			}
			transferService, err := NewTransferService(Config{
				Backend:             backend,
				Authorizer:          providerAuthorizer{},
				Transfers:           NewMemoryTransferStore(),
				Keys:                NewMemoryEncryptionKeyStore(),
				MultipartThreshold:  5 * 1024 * 1024,
				EncryptionChunkSize: 64 * 1024,
				InitialPartBatch:    4,
				DefaultPartSize:     16 * 1024 * 1024,
				MaximumObjectSize:   100 * 1024 * 1024,
				MaximumPartCount:    1000,
			})
			if err != nil {
				t.Fatalf("NewTransferService(): %v", err)
			}
			grpcClient := startBufconnClient(t, transferService)

			verifyEncryptedSingleRPC(t, ctx, grpcClient)
			verifyEncryptedMultipartRPC(t, ctx, grpcClient)
		})
	}
}

func verifyEncryptedSingleRPC(
	t *testing.T,
	ctx context.Context,
	client transferpb.TransferServiceClient,
) {
	t.Helper()

	fixture, err := integration.FixtureByName("50-kib")
	if err != nil {
		t.Fatalf("FixtureByName(): %v", err)
	}
	source, err := fixture.Open()
	if err != nil {
		t.Fatalf("fixture.Open(): %v", err)
	}
	plaintext, err := io.ReadAll(source)
	if err != nil {
		t.Fatalf("read fixture: %v", err)
	}
	size := uint64(len(plaintext))
	initialized, err := client.InitializeTransfer(
		ctx,
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "rpc-single",
			ObjectId:            "rpc-single-object",
			PlaintextSize:       &size,
			ContentType:         "application/octet-stream",
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(single): %v", err)
	}
	encrypted, err := encryption.EncryptBytes(
		plaintext,
		initialized.GetEncryption().GetKey(),
		initialized.GetEncryption().GetContextId(),
		int(initialized.GetEncryption().GetChunkSize()),
	)
	if err != nil {
		t.Fatalf("EncryptBytes(): %v", err)
	}
	performGRPCSignedRequest(
		t,
		initialized.GetSinglePut().GetRequest(),
		bytes.NewReader(encrypted),
		int64(len(encrypted)),
		io.Discard,
	)
	if _, err := client.CompleteTransfer(
		ctx,
		&transferpb.CompleteTransferRequest{
			TransferId: initialized.GetTransferId(),
		},
	); err != nil {
		t.Fatalf("CompleteTransfer(single): %v", err)
	}

	download, err := client.AuthorizeDownload(
		ctx,
		&transferpb.AuthorizeDownloadRequest{
			ClientTransferId: "rpc-single-download",
			ObjectId:         initialized.GetObjectId(),
		},
	)
	if err != nil {
		t.Fatalf("AuthorizeDownload(single): %v", err)
	}
	var ciphertext bytes.Buffer
	performGRPCSignedRequest(
		t,
		download.GetRequest(),
		nil,
		0,
		&ciphertext,
	)
	decrypted, err := encryption.DecryptBytes(
		ciphertext.Bytes(),
		download.GetEncryption().GetKey(),
		download.GetEncryption().GetContextId(),
		uint64(len(plaintext)),
	)
	if err != nil {
		t.Fatalf("DecryptBytes(single): %v", err)
	}
	if !bytes.Equal(decrypted, plaintext) {
		t.Fatal("single transfer plaintext mismatch")
	}
}

func verifyEncryptedMultipartRPC(
	t *testing.T,
	ctx context.Context,
	client transferpb.TransferServiceClient,
) {
	t.Helper()

	fixture, err := integration.FixtureByName("32-mib")
	if err != nil {
		t.Fatalf("FixtureByName(): %v", err)
	}
	plaintext, err := fixture.Open()
	if err != nil {
		t.Fatalf("fixture.Open(): %v", err)
	}
	encryptedFile, err := os.CreateTemp(t.TempDir(), "encrypted-*")
	if err != nil {
		t.Fatalf("CreateTemp(encrypted): %v", err)
	}
	size := uint64(fixture.Size)
	initialized, err := client.InitializeTransfer(
		ctx,
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "rpc-multipart",
			ObjectId:            "rpc-multipart-object",
			PlaintextSize:       &size,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(multipart): %v", err)
	}
	encryptionOptions := encryption.EncryptOptions{
		Key:         initialized.GetEncryption().GetKey(),
		ContextID:   initialized.GetEncryption().GetContextId(),
		ChunkSize:   int(initialized.GetEncryption().GetChunkSize()),
		KnownLength: &size,
	}
	if err := encryption.Encrypt(encryptedFile, plaintext, encryptionOptions); err != nil {
		t.Fatalf("Encrypt(multipart): %v", err)
	}
	fileInfo, err := encryptedFile.Stat()
	if err != nil {
		t.Fatalf("Stat(encrypted): %v", err)
	}
	authorizations := initialized.GetMultipart().GetInitialParts()
	parts := make([]*transferpb.UploadedPart, 0, len(authorizations))
	offset := int64(0)
	for index, authorization := range authorizations {
		remaining := fileInfo.Size() - offset
		partSize := int64(initialized.GetMultipart().GetPartSize())
		if remaining < partSize {
			partSize = remaining
		}
		if partSize <= 0 {
			t.Fatal("multipart has no encrypted bytes for authorization")
		}
		section := io.NewSectionReader(encryptedFile, offset, partSize)
		etag := performGRPCPart(t, authorization, section, partSize)
		parts = append(parts, &transferpb.UploadedPart{
			PartNumber: authorization.GetPartNumber(),
			Etag:       etag,
			Size:       uint64(partSize),
		})
		offset += partSize
		if index == len(authorizations)-1 && offset < fileInfo.Size() {
			t.Fatal("initial authorizations did not cover encrypted object")
		}
	}
	listed, err := client.ListParts(
		ctx,
		&transferpb.ListPartsRequest{
			TransferId: initialized.GetTransferId(),
		},
	)
	if err != nil {
		t.Fatalf("ListParts(): %v", err)
	}
	if len(listed.GetParts()) != len(parts) {
		t.Fatalf("listed parts = %d, want %d", len(listed.GetParts()), len(parts))
	}
	completed, err := client.CompleteTransfer(
		ctx,
		&transferpb.CompleteTransferRequest{
			TransferId: initialized.GetTransferId(),
			Parts:      parts,
		},
	)
	if err != nil {
		t.Fatalf("CompleteTransfer(multipart): %v", err)
	}

	download, err := client.AuthorizeDownload(
		ctx,
		&transferpb.AuthorizeDownloadRequest{
			ClientTransferId: "rpc-multipart-download",
			ObjectId:         initialized.GetObjectId(),
			VersionId:        completed.GetVersionId(),
		},
	)
	if err != nil {
		t.Fatalf("AuthorizeDownload(multipart): %v", err)
	}
	ciphertextFile, err := os.CreateTemp(t.TempDir(), "ciphertext-*")
	if err != nil {
		t.Fatalf("CreateTemp(ciphertext): %v", err)
	}
	performGRPCSignedRequest(
		t,
		download.GetRequest(),
		nil,
		0,
		ciphertextFile,
	)
	if _, err := ciphertextFile.Seek(0, io.SeekStart); err != nil {
		t.Fatalf("Seek(ciphertext): %v", err)
	}
	decryptedHash := sha256.New()
	limit := uint64(fixture.Size)
	if err := encryption.Decrypt(
		decryptedHash,
		ciphertextFile,
		encryption.DecryptOptions{
			Key:          download.GetEncryption().GetKey(),
			ContextID:    download.GetEncryption().GetContextId(),
			MaxPlaintext: limit,
		},
	); err != nil {
		t.Fatalf("Decrypt(multipart): %v", err)
	}
	if actual := hex.EncodeToString(decryptedHash.Sum(nil)); actual != fixture.SHA256 {
		t.Fatalf("multipart SHA-256 = %s, want %s", actual, fixture.SHA256)
	}
}

func performGRPCPart(
	t *testing.T,
	authorization *transferpb.UploadPartAuthorization,
	body io.Reader,
	size int64,
) string {
	t.Helper()

	request, err := http.NewRequest(
		http.MethodPut,
		authorization.GetRequest().GetUrl(),
		body,
	)
	if err != nil {
		t.Fatalf("NewRequest(part): %v", err)
	}
	for _, header := range authorization.GetRequest().GetHeaders() {
		request.Header.Add(header.GetName(), header.GetValue())
	}
	request.ContentLength = size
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
		t.Fatal("upload part ETag is empty")
	}
	return etag
}

func performGRPCSignedRequest(
	t *testing.T,
	authorization *transferpb.SignedRequest,
	body io.Reader,
	contentLength int64,
	destination io.Writer,
) {
	t.Helper()

	method := http.MethodPut
	if authorization.GetMethod() == transferpb.HttpMethod_HTTP_METHOD_GET {
		method = http.MethodGet
	}
	request, err := http.NewRequest(method, authorization.GetUrl(), body)
	if err != nil {
		t.Fatalf("NewRequest: %v", err)
	}
	for _, header := range authorization.GetHeaders() {
		request.Header.Add(header.GetName(), header.GetValue())
	}
	request.ContentLength = contentLength
	response, err := (&http.Client{Timeout: 2 * time.Minute}).Do(request)
	if err != nil {
		t.Fatalf("%s: %v", method, err)
	}
	defer func() {
		if err := response.Body.Close(); err != nil {
			t.Errorf("close response body: %v", err)
		}
	}()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		errorBody, _ := io.ReadAll(response.Body)
		t.Fatalf("%s status %d: %s", method, response.StatusCode, errorBody)
	}
	if _, err := io.Copy(destination, response.Body); err != nil {
		t.Fatalf("copy response: %v", err)
	}
}

func startBufconnClient(
	t *testing.T,
	service *TransferService,
) transferpb.TransferServiceClient {
	t.Helper()

	grpcServer, err := NewGRPCServer(GRPCTransportConfig{AllowInsecure: true})
	if err != nil {
		t.Fatalf("NewGRPCServer(): %v", err)
	}
	service.Register(grpcServer)
	listener := bufconn.Listen(1024 * 1024)
	go func() {
		_ = grpcServer.Serve(listener)
	}()
	t.Cleanup(grpcServer.Stop)
	connection, err := grpc.NewClient(
		"passthrough:///backend",
		grpc.WithContextDialer(func(context.Context, string) (net.Conn, error) {
			return listener.Dial()
		}),
		grpc.WithTransportCredentials(insecure.NewCredentials()),
	)
	if err != nil {
		t.Fatalf("grpc.NewClient(): %v", err)
	}
	t.Cleanup(func() {
		_ = connection.Close()
	})
	return transferpb.NewTransferServiceClient(connection)
}

type providerAuthorizer struct{}

func (providerAuthorizer) Authorize(
	context.Context,
	AuthorizationRequest,
) error {
	return nil
}
