package server

import (
	"bytes"
	"context"
	"errors"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/status"
	"google.golang.org/grpc/test/bufconn"
	"google.golang.org/protobuf/proto"

	transferpb "github.com/portsocial/s3transfer/go/gen/s3transfer/v1"
	"github.com/portsocial/s3transfer/go/protocol"
	"github.com/portsocial/s3transfer/go/signing"
)

func TestTransferServiceOverNativeGRPC(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakeBackend{})
	server, err := NewGRPCServer(GRPCTransportConfig{AllowInsecure: true})
	if err != nil {
		t.Fatalf("NewGRPCServer(): %v", err)
	}
	service.Register(server)
	listener := bufconn.Listen(1024 * 1024)
	go func() {
		_ = server.Serve(listener)
	}()
	t.Cleanup(server.Stop)

	connection, err := grpc.NewClient(
		"passthrough:///bufnet",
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
	client := transferpb.NewTransferServiceClient(connection)
	plaintextSize := uint64(1)
	response, err := client.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "grpc-client",
			ObjectId:            "grpc-object",
			PlaintextSize:       &plaintextSize,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer RPC: %v", err)
	}
	if response.GetTransferId() == "" {
		t.Fatal("transfer ID is empty")
	}
}

func TestGRPCTransportRequiresExplicitLocalInsecureMode(t *testing.T) {
	t.Parallel()

	if _, err := NewGRPCServer(GRPCTransportConfig{}); err == nil {
		t.Fatal("NewGRPCServer accepted missing TLS")
	}
	server, err := NewGRPCServer(GRPCTransportConfig{
		AllowInsecure: true,
	})
	if err != nil {
		t.Fatalf("NewGRPCServer(insecure): %v", err)
	}
	server.Stop()
}

func TestGRPCWebOriginPolicy(t *testing.T) {
	t.Parallel()

	policy := grpcWebOriginPolicy([]string{
		"https://app.example.test",
		"https://admin.example.test",
	})
	if !policy("https://app.example.test") {
		t.Fatal("configured origin was denied")
	}
	if policy("https://evil.example.test") {
		t.Fatal("unconfigured origin was allowed")
	}
}

func TestGRPCWebHandlerUsesExplicitOrigins(t *testing.T) {
	t.Parallel()

	server, err := NewGRPCServer(GRPCTransportConfig{AllowInsecure: true})
	if err != nil {
		t.Fatalf("NewGRPCServer(): %v", err)
	}
	t.Cleanup(server.Stop)
	handler, err := NewGRPCWebHandler(server, GRPCTransportConfig{
		AllowedWebOrigins: []string{"https://app.example.test"},
	})
	if err != nil {
		t.Fatalf("NewGRPCWebHandler(): %v", err)
	}

	for _, test := range []struct {
		origin string
		denied bool
	}{
		{origin: "https://app.example.test", denied: false},
		{origin: "https://evil.example.test", denied: true},
	} {
		request := httptest.NewRequest(
			http.MethodPost,
			"/s3transfer.v1.TransferService/InitializeTransfer",
			strings.NewReader("0"),
		)
		request.Header.Set("Content-Type", "application/grpc-web-text+proto")
		request.Header.Set("Origin", test.origin)
		response := httptest.NewRecorder()
		handler.ServeHTTP(response, request)
		if test.denied && response.Code != http.StatusForbidden {
			t.Fatalf(
				"origin %q status = %d, want 403",
				test.origin,
				response.Code,
			)
		}
		if !test.denied && response.Code == http.StatusForbidden {
			t.Fatalf("allowed origin %q was forbidden", test.origin)
		}
	}
}

func TestInitializeSingleEncryptedTransfer(t *testing.T) {
	t.Parallel()

	backend := &fakeBackend{}
	service := newTestService(t, backend)
	plaintextSize := uint64(50 * 1024)

	response, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "single-client-id",
			ObjectId:            "single-object",
			PlaintextSize:       &plaintextSize,
			ContentType:         "application/octet-stream",
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	if response.GetStrategy() != transferpb.TransferStrategy_TRANSFER_STRATEGY_SINGLE_PUT {
		t.Fatalf("strategy = %s", response.GetStrategy())
	}
	if response.GetSinglePut().GetRequest().GetUrl() == "" {
		t.Fatal("single PUT URL is empty")
	}
	encryption := response.GetEncryption()
	if len(encryption.GetKey()) != 32 {
		t.Fatalf("key length = %d, want 32", len(encryption.GetKey()))
	}
	if len(encryption.GetContextId()) != 16 {
		t.Fatalf("context length = %d, want 16", len(encryption.GetContextId()))
	}
	if backend.putSize == nil || *backend.putSize <= plaintextSize {
		t.Fatal("encrypted single-PUT size did not include envelope overhead")
	}
}

func TestInitializeMultipartAndPresignParts(t *testing.T) {
	t.Parallel()

	backend := &fakeBackend{
		createUpload: signing.MultipartUpload{
			UploadID:         "upload-id",
			ObjectID:         "large-object",
			PartSize:         16 * 1024 * 1024,
			MaximumPartCount: 1000,
		},
	}
	service := newTestService(t, backend)
	plaintextSize := uint64(40 * 1024 * 1024)

	initialize, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "multipart-client-id",
			ObjectId:            "large-object",
			PlaintextSize:       &plaintextSize,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	multipart := initialize.GetMultipart()
	if multipart == nil {
		t.Fatal("multipart authorization is nil")
	}
	if multipart.GetUploadId() != "upload-id" {
		t.Fatalf("upload ID = %q", multipart.GetUploadId())
	}
	if len(multipart.GetInitialParts()) != 3 {
		t.Fatalf("initial part count = %d, want 3", len(multipart.GetInitialParts()))
	}

	parts, err := service.PresignParts(
		context.Background(),
		&transferpb.PresignPartsRequest{
			TransferId:  initialize.GetTransferId(),
			PartNumbers: []uint32{3},
		},
	)
	if err != nil {
		t.Fatalf("PresignParts(): %v", err)
	}
	if len(parts.GetParts()) != 1 || parts.GetParts()[0].GetPartNumber() != 3 {
		t.Fatalf("parts = %+v", parts.GetParts())
	}
}

func TestAuthorizeDownloadUsesStoredEncryptionKey(t *testing.T) {
	t.Parallel()

	backend := &fakeBackend{}
	service := newTestService(t, backend)
	plaintextSize := uint64(1024)
	initialized, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "download-client-id",
			ObjectId:            "encrypted-object",
			PlaintextSize:       &plaintextSize,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	if _, err := service.CompleteTransfer(
		context.Background(),
		&transferpb.CompleteTransferRequest{
			TransferId: initialized.GetTransferId(),
		},
	); err != nil {
		t.Fatalf("CompleteTransfer(): %v", err)
	}

	response, err := service.AuthorizeDownload(
		context.Background(),
		&transferpb.AuthorizeDownloadRequest{
			ClientTransferId: "download-transfer",
			ObjectId:         "encrypted-object",
		},
	)
	if err != nil {
		t.Fatalf("AuthorizeDownload(): %v", err)
	}
	if len(response.GetEncryption().GetKey()) != 32 {
		t.Fatalf("download key length = %d", len(response.GetEncryption().GetKey()))
	}
	if string(response.GetEncryption().GetContextId()) !=
		string(initialized.GetEncryption().GetContextId()) {
		t.Fatal("download encryption context changed")
	}
}

func TestAuthorizationDeniedUsesPermissionDenied(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakeBackend{})
	service.authorizer = denyingAuthorizer{}
	plaintextSize := uint64(1)
	_, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "denied",
			ObjectId:            "object",
			PlaintextSize:       &plaintextSize,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		},
	)
	if status.Code(err) != codes.PermissionDenied {
		t.Fatalf("status = %s, want PermissionDenied; error: %v", status.Code(err), err)
	}
}

func TestEncryptionKeysAreTransferScoped(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakeBackend{})
	size := uint64(50 * 1024)
	initialize := func(clientID string) *transferpb.InitializeTransferResponse {
		response, err := service.InitializeTransfer(
			context.Background(),
			&transferpb.InitializeTransferRequest{
				ClientTransferId:    clientID,
				ObjectId:            "shared-object",
				PlaintextSize:       &size,
				EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
			},
		)
		if err != nil {
			t.Fatalf("InitializeTransfer(%s): %v", clientID, err)
		}
		return response
	}

	first := initialize("first")
	second := initialize("second")
	if bytes.Equal(first.GetEncryption().GetKey(), second.GetEncryption().GetKey()) {
		t.Fatal("independent transfers reused an encryption key")
	}
	if _, err := service.AbortTransfer(
		context.Background(),
		&transferpb.AbortTransferRequest{TransferId: first.GetTransferId()},
	); err != nil {
		t.Fatalf("AbortTransfer(first): %v", err)
	}
	if _, err := service.CompleteTransfer(
		context.Background(),
		&transferpb.CompleteTransferRequest{TransferId: second.GetTransferId()},
	); err != nil {
		t.Fatalf("CompleteTransfer(second): %v", err)
	}
	download, err := service.AuthorizeDownload(
		context.Background(),
		&transferpb.AuthorizeDownloadRequest{
			ClientTransferId: "download",
			ObjectId:         "shared-object",
		},
	)
	if err != nil {
		t.Fatalf("AuthorizeDownload(): %v", err)
	}
	if !bytes.Equal(download.GetEncryption().GetKey(), second.GetEncryption().GetKey()) {
		t.Fatal("aborting first transfer removed or changed second transfer key")
	}
}

func TestPendingTransferDoesNotShadowCommittedObjectKey(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakeBackend{})
	size := uint64(50 * 1024)
	initialize := func(clientID string) *transferpb.InitializeTransferResponse {
		response, err := service.InitializeTransfer(
			context.Background(),
			&transferpb.InitializeTransferRequest{
				ClientTransferId:    clientID,
				ObjectId:            "pending-object",
				PlaintextSize:       &size,
				EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
			},
		)
		if err != nil {
			t.Fatalf("InitializeTransfer(%s): %v", clientID, err)
		}
		return response
	}

	committed := initialize("committed")
	if _, err := service.CompleteTransfer(
		context.Background(),
		&transferpb.CompleteTransferRequest{
			TransferId: committed.GetTransferId(),
		},
	); err != nil {
		t.Fatalf("CompleteTransfer(committed): %v", err)
	}
	_ = initialize("pending")
	download, err := service.AuthorizeDownload(
		context.Background(),
		&transferpb.AuthorizeDownloadRequest{
			ClientTransferId: "download",
			ObjectId:         "pending-object",
		},
	)
	if err != nil {
		t.Fatalf("AuthorizeDownload(): %v", err)
	}
	if !bytes.Equal(download.GetEncryption().GetKey(), committed.GetEncryption().GetKey()) {
		t.Fatal("pending transfer shadowed committed object key")
	}
}

func TestRenewDownloadUsesDownloadPolicy(t *testing.T) {
	t.Parallel()

	backend := &fakeBackend{
		createUpload: signing.MultipartUpload{
			UploadID:         "upload",
			ObjectID:         "object",
			PartSize:         16 * 1024 * 1024,
			MaximumPartCount: 1000,
		},
		completion: signing.Completion{
			ObjectID:  "object",
			VersionID: "version-1",
		},
	}
	service := newTestService(t, backend)
	service.authorizer = denyDownloadAuthorizer{}
	size := uint64(40 * 1024 * 1024)
	initialized, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "renew-download",
			ObjectId:            "object",
			PlaintextSize:       &size,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	_, err = service.CompleteTransfer(
		context.Background(),
		&transferpb.CompleteTransferRequest{
			TransferId: initialized.GetTransferId(),
			Parts: []*transferpb.UploadedPart{
				{PartNumber: 1, Etag: `"one"`, Size: 16 * 1024 * 1024},
				{PartNumber: 2, Etag: `"two"`, Size: 16 * 1024 * 1024},
				{PartNumber: 3, Etag: `"three"`, Size: 8 * 1024 * 1024},
			},
		},
	)
	if err != nil {
		t.Fatalf("CompleteTransfer(): %v", err)
	}
	_, err = service.RenewAuthorization(
		context.Background(),
		&transferpb.RenewAuthorizationRequest{
			TransferId: initialized.GetTransferId(),
			Target:     transferpb.RenewalTarget_RENEWAL_TARGET_DOWNLOAD,
		},
	)
	if status.Code(err) != codes.PermissionDenied {
		t.Fatalf("renew status = %s, want PermissionDenied", status.Code(err))
	}
	if backend.getVersionID != "" {
		t.Fatalf("backend called before policy denial with version %q", backend.getVersionID)
	}
}

func TestCompletedSinglePUTCannotRenewUpload(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakeBackend{})
	size := uint64(1)
	initialized, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "completed-single",
			ObjectId:            "object",
			PlaintextSize:       &size,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	if _, err := service.CompleteTransfer(
		context.Background(),
		&transferpb.CompleteTransferRequest{
			TransferId: initialized.GetTransferId(),
		},
	); err != nil {
		t.Fatalf("CompleteTransfer(): %v", err)
	}
	_, err = service.RenewAuthorization(
		context.Background(),
		&transferpb.RenewAuthorizationRequest{
			TransferId: initialized.GetTransferId(),
			Target:     transferpb.RenewalTarget_RENEWAL_TARGET_SINGLE_PUT,
		},
	)
	if status.Code(err) != codes.FailedPrecondition {
		t.Fatalf("renew status = %s, want FailedPrecondition", status.Code(err))
	}
}

func TestDownloadRenewUsesCompletedVersion(t *testing.T) {
	t.Parallel()

	backend := &fakeBackend{
		createUpload: signing.MultipartUpload{
			UploadID:         "upload",
			ObjectID:         "object",
			PartSize:         16 * 1024 * 1024,
			MaximumPartCount: 1000,
		},
		completion: signing.Completion{
			ObjectID:  "object",
			VersionID: "version-1",
		},
	}
	service := newTestService(t, backend)
	size := uint64(40 * 1024 * 1024)
	initialized, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "versioned-download",
			ObjectId:            "object",
			PlaintextSize:       &size,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	if _, err := service.CompleteTransfer(
		context.Background(),
		&transferpb.CompleteTransferRequest{
			TransferId: initialized.GetTransferId(),
			Parts: []*transferpb.UploadedPart{
				{PartNumber: 1, Etag: `"one"`, Size: 16 * 1024 * 1024},
				{PartNumber: 2, Etag: `"two"`, Size: 16 * 1024 * 1024},
				{PartNumber: 3, Etag: `"three"`, Size: 8 * 1024 * 1024},
			},
		},
	); err != nil {
		t.Fatalf("CompleteTransfer(): %v", err)
	}
	if _, err := service.RenewAuthorization(
		context.Background(),
		&transferpb.RenewAuthorizationRequest{
			TransferId: initialized.GetTransferId(),
			Target:     transferpb.RenewalTarget_RENEWAL_TARGET_DOWNLOAD,
		},
	); err != nil {
		t.Fatalf("RenewAuthorization(): %v", err)
	}
	if backend.getVersionID != "version-1" {
		t.Fatalf("renewed version = %q, want version-1", backend.getVersionID)
	}
}

func TestMultipartPartAuthorizationBoundedBySize(t *testing.T) {
	t.Parallel()

	backend := &fakeBackend{
		createUpload: signing.MultipartUpload{
			UploadID:         "upload",
			ObjectID:         "object",
			PartSize:         16 * 1024 * 1024,
			MaximumPartCount: 1000,
		},
	}
	service := newTestService(t, backend)
	size := uint64(40 * 1024 * 1024)
	initialized, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "bounded-parts",
			ObjectId:            "object",
			PlaintextSize:       &size,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	_, err = service.PresignParts(
		context.Background(),
		&transferpb.PresignPartsRequest{
			TransferId:  initialized.GetTransferId(),
			PartNumbers: []uint32{4},
		},
	)
	if status.Code(err) != codes.InvalidArgument {
		t.Fatalf("PresignParts status = %s, want InvalidArgument", status.Code(err))
	}
}

func TestInitializeIdempotencyIncludesMultipartPreferences(t *testing.T) {
	t.Parallel()

	backend := &fakeBackend{
		createUpload: signing.MultipartUpload{
			UploadID:         "upload",
			ObjectID:         "object",
			PartSize:         16 * 1024 * 1024,
			MaximumPartCount: 1000,
		},
	}
	service := newTestService(t, backend)
	size := uint64(40 * 1024 * 1024)
	request := &transferpb.InitializeTransferRequest{
		ClientTransferId:    "preference-key",
		ObjectId:            "object",
		PlaintextSize:       &size,
		PreferredPartSize:   16 * 1024 * 1024,
		MaximumPartCount:    100,
		EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
	}
	if _, err := service.InitializeTransfer(context.Background(), request); err != nil {
		t.Fatalf("InitializeTransfer(first): %v", err)
	}

	changed := proto.Clone(request).(*transferpb.InitializeTransferRequest)
	changed.PreferredPartSize = 8 * 1024 * 1024
	_, err := service.InitializeTransfer(context.Background(), changed)
	if status.Code(err) != codes.AlreadyExists {
		t.Fatalf("changed preference status = %s, want AlreadyExists", status.Code(err))
	}
}

func TestIdempotencyReplayChecksExistingTransferOwnership(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakeBackend{})
	service.authorizer = denyExistingTransferAuthorizer{}
	size := uint64(1)
	request := &transferpb.InitializeTransferRequest{
		ClientTransferId:    "owned-transfer",
		ObjectId:            "object",
		PlaintextSize:       &size,
		EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
	}
	if _, err := service.InitializeTransfer(context.Background(), request); err != nil {
		t.Fatalf("InitializeTransfer(first): %v", err)
	}
	_, err := service.InitializeTransfer(context.Background(), request)
	if status.Code(err) != codes.PermissionDenied {
		t.Fatalf("idempotency replay status = %s, want PermissionDenied", status.Code(err))
	}
}

func TestConcurrentIdenticalInitializationReturnsWinner(t *testing.T) {
	t.Parallel()

	backend := &fakeBackend{}
	store := newRacingTransferStore()
	service := newTestService(t, backend)
	service.transfers = store
	winner := TransferRecord{
		ID:                    "winner-id",
		ClientTransferID:      "race-key",
		ObjectID:              "race-object",
		Strategy:              transferpb.TransferStrategy_TRANSFER_STRATEGY_SINGLE_PUT,
		PlaintextSize:         uint64Pointer(1),
		TransportSize:         uint64Pointer(1),
		Encryption:            transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		RequestedPartSize:     16 * 1024 * 1024,
		RequestedMaximumParts: 1000,
		Response: &transferpb.InitializeTransferResponse{
			TransferId: "winner-id",
			ObjectId:   "race-object",
		},
	}
	store.winner = winner
	size := uint64(1)
	response, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "race-key",
			ObjectId:            "race-object",
			PlaintextSize:       &size,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	if response.GetTransferId() != winner.ID {
		t.Fatalf("transfer ID = %q, want winner %q", response.GetTransferId(), winner.ID)
	}
}

func TestAbortReportsKeyCleanupFailure(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakeBackend{})
	keys := &failingDeleteKeyStore{
		MemoryEncryptionKeyStore: NewMemoryEncryptionKeyStore(),
	}
	service.keys = keys
	size := uint64(1)
	initialized, err := service.InitializeTransfer(
		context.Background(),
		&transferpb.InitializeTransferRequest{
			ClientTransferId:    "cleanup-failure",
			ObjectId:            "object",
			PlaintextSize:       &size,
			EncryptionAlgorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
		},
	)
	if err != nil {
		t.Fatalf("InitializeTransfer(): %v", err)
	}
	_, err = service.AbortTransfer(
		context.Background(),
		&transferpb.AbortTransferRequest{
			TransferId: initialized.GetTransferId(),
		},
	)
	if status.Code(err) != codes.Internal {
		t.Fatalf("AbortTransfer status = %s, want Internal", status.Code(err))
	}
	loaded, found, loadErr := service.transfers.Load(
		context.Background(),
		initialized.GetTransferId(),
	)
	if loadErr != nil || !found {
		t.Fatalf("Load transfer: found=%t err=%v", found, loadErr)
	}
	if loaded.State != TransferStateAborting {
		t.Fatalf("state after cleanup failure = %d, want Aborting", loaded.State)
	}
	_, err = service.CompleteTransfer(
		context.Background(),
		&transferpb.CompleteTransferRequest{
			TransferId: initialized.GetTransferId(),
		},
	)
	if status.Code(err) != codes.FailedPrecondition {
		t.Fatalf("completion during abort status = %s", status.Code(err))
	}
}

func newTestService(t *testing.T, backend *fakeBackend) *TransferService {
	t.Helper()

	service, err := NewTransferService(Config{
		Backend:             backend,
		Authorizer:          allowingAuthorizer{},
		Transfers:           NewMemoryTransferStore(),
		Keys:                NewMemoryEncryptionKeyStore(),
		MultipartThreshold:  32 * 1024 * 1024,
		EncryptionChunkSize: 64 * 1024,
		InitialPartBatch:    4,
		DefaultPartSize:     16 * 1024 * 1024,
		MaximumObjectSize:   1 << 40,
		MaximumPartCount:    1000,
	})
	if err != nil {
		t.Fatalf("NewTransferService(): %v", err)
	}
	return service
}

type fakeBackend struct {
	putSize      *uint64
	createUpload signing.MultipartUpload
	partNumbers  []uint32
	completion   signing.Completion
	getVersionID string
}

func (backend *fakeBackend) PresignPut(
	_ context.Context,
	_ string,
	size *uint64,
	_ string,
) (protocol.SignedRequest, error) {
	backend.putSize = size
	return fakeSignedRequest("/put"), nil
}

func (backend *fakeBackend) PresignGet(
	_ context.Context,
	_ string,
	versionID string,
) (protocol.SignedRequest, error) {
	backend.getVersionID = versionID
	return fakeSignedRequest("/get"), nil
}

func (backend *fakeBackend) CreateMultipart(
	_ context.Context,
	intent protocol.UploadIntent,
) (signing.MultipartUpload, error) {
	if backend.createUpload.UploadID == "" {
		backend.createUpload = signing.MultipartUpload{
			UploadID:         "upload-" + intent.ClientTransferID,
			ObjectID:         intent.ObjectID,
			PartSize:         16 * 1024 * 1024,
			MaximumPartCount: 1000,
		}
	}
	return backend.createUpload, nil
}

func (backend *fakeBackend) PresignParts(
	_ context.Context,
	_ string,
	_ string,
	partNumbers []uint32,
) ([]signing.PartAuthorization, error) {
	backend.partNumbers = append([]uint32{}, partNumbers...)
	parts := make([]signing.PartAuthorization, 0, len(partNumbers))
	for _, partNumber := range partNumbers {
		parts = append(parts, signing.PartAuthorization{
			PartNumber: partNumber,
			Request:    fakeSignedRequest("/part"),
		})
	}
	return parts, nil
}

func (backend *fakeBackend) ListParts(
	_ context.Context,
	_ string,
	_ string,
) ([]protocol.UploadedPart, error) {
	return []protocol.UploadedPart{}, nil
}

func (backend *fakeBackend) CompleteMultipart(
	_ context.Context,
	_ string,
	_ string,
	_ []protocol.UploadedPart,
) (signing.Completion, error) {
	return backend.completion, nil
}

func (backend *fakeBackend) AbortMultipart(
	_ context.Context,
	_ string,
	_ string,
) error {
	return nil
}

func fakeSignedRequest(path string) protocol.SignedRequest {
	method := protocol.MethodPut
	if path == "/get" {
		method = protocol.MethodGet
	}
	return protocol.SignedRequest{
		URL:       (&url.URL{Scheme: "https", Host: "storage.example.test", Path: path}).String(),
		Method:    method,
		ExpiresAt: time.Now().Add(time.Minute),
	}
}

type allowingAuthorizer struct{}

func (allowingAuthorizer) Authorize(
	context.Context,
	AuthorizationRequest,
) error {
	return nil
}

type denyingAuthorizer struct{}

func (denyingAuthorizer) Authorize(
	context.Context,
	AuthorizationRequest,
) error {
	return ErrPermissionDenied
}

type denyDownloadAuthorizer struct{}

func (denyDownloadAuthorizer) Authorize(
	_ context.Context,
	request AuthorizationRequest,
) error {
	if request.Operation == OperationDownload {
		return ErrPermissionDenied
	}
	return nil
}

type denyExistingTransferAuthorizer struct{}

func (denyExistingTransferAuthorizer) Authorize(
	_ context.Context,
	request AuthorizationRequest,
) error {
	if request.TransferID != "" {
		return ErrPermissionDenied
	}
	return nil
}

type racingTransferStore struct {
	winner      TransferRecord
	backendLoad bool
}

func newRacingTransferStore() *racingTransferStore {
	return &racingTransferStore{}
}

func (store *racingTransferStore) Save(
	context.Context,
	TransferRecord,
) error {
	return ErrConflict
}

func (store *racingTransferStore) Load(
	context.Context,
	string,
) (TransferRecord, bool, error) {
	return TransferRecord{}, false, nil
}

func (store *racingTransferStore) LoadClientTransfer(
	_ context.Context,
	clientTransferID string,
) (TransferRecord, bool, error) {
	if !store.backendLoad {
		store.backendLoad = true
		return TransferRecord{}, false, nil
	}
	return store.winner, clientTransferID == store.winner.ClientTransferID, nil
}

func (store *racingTransferStore) Transition(
	context.Context,
	string,
	TransferState,
	TransferState,
	string,
) (TransferRecord, error) {
	return TransferRecord{}, ErrConflict
}

type failingDeleteKeyStore struct {
	*MemoryEncryptionKeyStore
}

func (store *failingDeleteKeyStore) Delete(
	context.Context,
	string,
) error {
	return errors.New("delete failed")
}

func uint64Pointer(value uint64) *uint64 {
	return &value
}
