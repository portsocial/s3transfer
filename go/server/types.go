package server

import (
	"context"
	"errors"

	transferpb "github.com/portsocial/s3transfer/go/gen/s3transfer/v1"
	"github.com/portsocial/s3transfer/go/protocol"
	"github.com/portsocial/s3transfer/go/signing"
)

var (
	// ErrPermissionDenied is mapped to gRPC PermissionDenied.
	ErrPermissionDenied = errors.New("permission denied")
	// ErrNotFound is mapped to gRPC NotFound.
	ErrNotFound = errors.New("transfer not found")
	// ErrConflict is mapped to gRPC AlreadyExists/Aborted.
	ErrConflict = errors.New("transfer conflict")
)

// Backend is the transport-independent authorization and multipart boundary
// implemented by the Go signing package.
type Backend interface {
	PresignPut(
		context.Context,
		string,
		*uint64,
		string,
	) (protocol.SignedRequest, error)
	PresignGet(
		context.Context,
		string,
		string,
	) (protocol.SignedRequest, error)
	CreateMultipart(
		context.Context,
		protocol.UploadIntent,
	) (signing.MultipartUpload, error)
	PresignParts(
		context.Context,
		string,
		string,
		[]uint32,
	) ([]signing.PartAuthorization, error)
	ListParts(
		context.Context,
		string,
		string,
	) ([]protocol.UploadedPart, error)
	CompleteMultipart(
		context.Context,
		string,
		string,
		[]protocol.UploadedPart,
	) (signing.Completion, error)
	AbortMultipart(context.Context, string, string) error
}

// Operation identifies an authorization action.
type Operation string

const (
	// OperationInitialize permits an upload intent.
	OperationInitialize Operation = "initialize"
	// OperationPresignParts permits multipart part authorization.
	OperationPresignParts Operation = "presign_parts"
	// OperationListParts permits committed-part lookup.
	OperationListParts Operation = "list_parts"
	// OperationComplete permits multipart completion.
	OperationComplete Operation = "complete"
	// OperationAbort permits multipart abandonment.
	OperationAbort Operation = "abort"
	// OperationRenew permits replacement capability authorization.
	OperationRenew Operation = "renew"
	// OperationDownload permits direct download authorization.
	OperationDownload Operation = "download"
)

// AuthorizationRequest describes the object and action to authorize.
type AuthorizationRequest struct {
	Operation  Operation
	ObjectID   string
	TransferID string
}

// Authorizer provides application-specific identity and policy checks.
type Authorizer interface {
	Authorize(context.Context, AuthorizationRequest) error
}

// EncryptionKey stores sensitive object-key material in a backend-owned
// implementation.
type EncryptionKey struct {
	Algorithm transferpb.EncryptionAlgorithm
	Key       []byte
	ContextID []byte
	ChunkSize uint32
}

// EncryptionKeyStore stores transfer keys and makes them available by object
// and version after activation.
//
// All replicas must share a durable key store. Keep active keys available for
// as long as their objects need to be readable. Losing a key can leave an
// intact object in S3 that clients can no longer decrypt.
type EncryptionKeyStore interface {
	Save(context.Context, string, string, EncryptionKey) error
	Activate(context.Context, string, string) error
	LoadTransfer(context.Context, string) (EncryptionKey, bool, error)
	LoadObject(context.Context, string, string) (EncryptionKey, bool, error)
	Delete(context.Context, string) error
}

// TransferRecord is transport-independent upload state returned to gRPC
// coordination operations.
type TransferRecord struct {
	ID                    string
	ClientTransferID      string
	ObjectID              string
	Strategy              transferpb.TransferStrategy
	PlaintextSize         *uint64
	TransportSize         *uint64
	ContentType           string
	UploadID              string
	PartSize              uint64
	MaximumPartCount      uint32
	RequestedPartSize     uint64
	RequestedMaximumParts uint32
	Encryption            transferpb.EncryptionAlgorithm
	Response              *transferpb.InitializeTransferResponse
	Completed             bool
	VersionID             string
	State                 TransferState
}

// TransferState is a persistently claimed lifecycle state.
type TransferState uint8

const (
	// TransferStatePending admits presigning, part work, completion, or abort.
	TransferStatePending TransferState = iota + 1
	// TransferStateCompleting excludes abort while provider completion is in flight.
	TransferStateCompleting
	// TransferStateCompleted is a terminal successful state.
	TransferStateCompleted
	// TransferStateAborting excludes completion while cleanup is in flight.
	TransferStateAborting
	// TransferStateAborted is a terminal cancelled state.
	TransferStateAborted
)

// TransferStore persists idempotency and backend transfer ownership.
//
// For deployments with multiple replicas, use a shared, durable store so any
// replica can resume a transfer. Save must enforce client transfer ID uniqueness
// across replicas, and Transition must atomically check the expected state.
type TransferStore interface {
	Save(context.Context, TransferRecord) error
	Load(context.Context, string) (TransferRecord, bool, error)
	LoadClientTransfer(context.Context, string) (TransferRecord, bool, error)
	Transition(
		context.Context,
		string,
		TransferState,
		TransferState,
		string,
	) (TransferRecord, error)
}
