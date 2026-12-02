package server

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"math"
	"reflect"

	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/portsocial/s3transfer/go/encryption"
	transferpb "github.com/portsocial/s3transfer/go/gen/s3transfer/v1"
	"github.com/portsocial/s3transfer/go/protocol"
	"github.com/portsocial/s3transfer/go/signing"
)

const maximumSinglePutSize = 5 * 1024 * 1024 * 1024

// Config defines the reference transfer authorization service.
type Config struct {
	Backend             Backend
	Authorizer          Authorizer
	Transfers           TransferStore
	Keys                EncryptionKeyStore
	MultipartThreshold  uint64
	EncryptionChunkSize int
	InitialPartBatch    uint32
	DefaultPartSize     uint64
	MaximumObjectSize   uint64
	MaximumPartCount    uint32
}

// TransferService implements the generated unary gRPC authorization contract.
type TransferService struct {
	transferpb.UnimplementedTransferServiceServer

	backend    Backend
	authorizer Authorizer
	transfers  TransferStore
	keys       EncryptionKeyStore
	config     Config
}

// NewTransferService constructs a validated reference authorization service.
func NewTransferService(config Config) (*TransferService, error) {
	if isNilInterface(config.Backend) {
		return nil, fmt.Errorf("new transfer service: backend is required")
	}
	if isNilInterface(config.Authorizer) {
		return nil, fmt.Errorf("new transfer service: authorizer is required")
	}
	if isNilInterface(config.Transfers) {
		return nil, fmt.Errorf("new transfer service: transfer store is required")
	}
	if isNilInterface(config.Keys) {
		return nil, fmt.Errorf("new transfer service: key store is required")
	}
	if config.MultipartThreshold == 0 {
		return nil, fmt.Errorf("new transfer service: multipart threshold is required")
	}
	if config.EncryptionChunkSize < 1 ||
		config.EncryptionChunkSize > 1024*1024 {
		return nil, fmt.Errorf("new transfer service: encryption chunk size is invalid")
	}
	if config.InitialPartBatch == 0 || config.InitialPartBatch > 1000 {
		return nil, fmt.Errorf("new transfer service: initial part batch is invalid")
	}
	if config.DefaultPartSize < 5*1024*1024 ||
		config.DefaultPartSize > 5*1024*1024*1024 {
		return nil, fmt.Errorf("new transfer service: default part size is invalid")
	}
	if config.MaximumObjectSize == 0 {
		return nil, fmt.Errorf("new transfer service: maximum object size is required")
	}
	if config.MaximumPartCount == 0 || config.MaximumPartCount > 10000 {
		return nil, fmt.Errorf("new transfer service: part count is invalid")
	}
	return &TransferService{
		backend:    config.Backend,
		authorizer: config.Authorizer,
		transfers:  config.Transfers,
		keys:       config.Keys,
		config:     config,
	}, nil
}

// InitializeTransfer authorizes a single PUT or multipart upload.
func (service *TransferService) InitializeTransfer(
	ctx context.Context,
	request *transferpb.InitializeTransferRequest,
) (*transferpb.InitializeTransferResponse, error) {
	intent, algorithm, err := uploadIntent(request, service.config)
	if err != nil {
		return nil, status.Error(codes.InvalidArgument, err.Error())
	}
	requestedIntent := intent
	if err := service.authorize(ctx, AuthorizationRequest{
		Operation: OperationInitialize,
		ObjectID:  request.ObjectId,
	}); err != nil {
		return nil, mapError(err)
	}

	if existing, found, err := service.transfers.LoadClientTransfer(
		ctx,
		request.ClientTransferId,
	); err != nil {
		return nil, status.Error(codes.Internal, "load idempotency state failed")
	} else if found {
		if !sameInitialization(existing, intent, algorithm) {
			return nil, status.Error(
				codes.AlreadyExists,
				"client transfer ID was reused with a different request",
			)
		}
		if err := service.authorize(ctx, AuthorizationRequest{
			Operation:  OperationInitialize,
			ObjectID:   existing.ObjectID,
			TransferID: existing.ID,
		}); err != nil {
			return nil, mapError(err)
		}
		return cloneInitializeResponse(existing.Response), nil
	}

	transferID, err := newID()
	if err != nil {
		return nil, status.Error(codes.Internal, "generate transfer ID failed")
	}
	encryptionKey, transportSize, err := service.authorizationKey(
		algorithm,
		intent.PlaintextSize,
	)
	if err != nil {
		return nil, mapError(err)
	}
	intent.PlaintextSize = transportSize

	var response *transferpb.InitializeTransferResponse
	record := TransferRecord{
		ID:                    transferID,
		ClientTransferID:      request.ClientTransferId,
		ObjectID:              request.ObjectId,
		PlaintextSize:         copyUint64Pointer(request.PlaintextSize),
		TransportSize:         copyUint64Pointer(transportSize),
		ContentType:           request.ContentType,
		Encryption:            request.EncryptionAlgorithm,
		MaximumPartCount:      service.config.MaximumPartCount,
		RequestedPartSize:     intent.PreferredPartSize,
		RequestedMaximumParts: intent.MaximumPartCount,
	}
	if request.MaximumPartCount > 0 {
		record.MaximumPartCount = request.MaximumPartCount
	}

	multipart := transportSize == nil ||
		*transportSize > service.config.MultipartThreshold ||
		*transportSize > maximumSinglePutSize
	if multipart {
		upload, err := service.backend.CreateMultipart(ctx, intent)
		if err != nil {
			return nil, mapBackendError("create multipart", err)
		}
		record.Strategy = transferpb.TransferStrategy_TRANSFER_STRATEGY_MULTIPART
		record.UploadID = upload.UploadID
		record.PartSize = upload.PartSize
		record.MaximumPartCount = upload.MaximumPartCount

		partNumbers := initialPartNumbers(
			transportSize,
			upload,
			service.config.InitialPartBatch,
		)
		parts, err := service.backend.PresignParts(
			ctx,
			upload.ObjectID,
			upload.UploadID,
			partNumbers,
		)
		if err != nil {
			_ = service.backend.AbortMultipart(ctx, upload.ObjectID, upload.UploadID)
			return nil, mapBackendError("presign initial parts", err)
		}
		mappedParts, err := mapParts(parts)
		if err != nil {
			_ = service.backend.AbortMultipart(ctx, upload.ObjectID, upload.UploadID)
			return nil, status.Error(codes.Internal, "encode presigned parts failed")
		}
		response = &transferpb.InitializeTransferResponse{
			TransferId: transferID,
			ObjectId:   upload.ObjectID,
			Strategy:   transferpb.TransferStrategy_TRANSFER_STRATEGY_MULTIPART,
			Authorization: &transferpb.InitializeTransferResponse_Multipart{
				Multipart: &transferpb.MultipartAuthorization{
					UploadId:         upload.UploadID,
					PartSize:         upload.PartSize,
					MaximumPartCount: upload.MaximumPartCount,
					InitialParts:     mappedParts,
				},
			},
		}
	} else {
		requested, err := service.backend.PresignPut(
			ctx,
			intent.ObjectID,
			transportSize,
			intent.ContentType,
		)
		if err != nil {
			return nil, mapBackendError("presign PUT", err)
		}
		signed, err := signedRequestToProto(requested, protocol.MethodPut)
		if err != nil {
			return nil, status.Error(codes.Internal, "encode presigned request failed")
		}
		record.Strategy = transferpb.TransferStrategy_TRANSFER_STRATEGY_SINGLE_PUT
		response = &transferpb.InitializeTransferResponse{
			TransferId: transferID,
			ObjectId:   intent.ObjectID,
			Strategy:   transferpb.TransferStrategy_TRANSFER_STRATEGY_SINGLE_PUT,
			Authorization: &transferpb.InitializeTransferResponse_SinglePut{
				SinglePut: &transferpb.SinglePutAuthorization{Request: signed},
			},
		}
	}

	if algorithm == transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM {
		if err := service.keys.Save(
			ctx,
			record.ID,
			record.ObjectID,
			encryptionKey,
		); err != nil {
			return nil, status.Error(codes.Internal, "store encryption key failed")
		}
		response.Encryption = encryptionToProto(encryptionKey)
	}
	record.Response = response
	if err := service.transfers.Save(ctx, record); err != nil {
		var cleanupErrors []error
		if record.Encryption ==
			transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM {
			if deleteErr := service.keys.Delete(ctx, record.ID); deleteErr != nil {
				cleanupErrors = append(cleanupErrors, deleteErr)
			}
		}
		if record.UploadID != "" {
			if abortErr := service.backend.AbortMultipart(
				ctx,
				record.ObjectID,
				record.UploadID,
			); abortErr != nil {
				cleanupErrors = append(cleanupErrors, abortErr)
			}
		}
		if errors.Is(err, ErrConflict) {
			existing, found, loadErr := service.transfers.LoadClientTransfer(
				ctx,
				request.ClientTransferId,
			)
			if loadErr == nil &&
				found &&
				sameInitialization(existing, requestedIntent, algorithm) &&
				len(cleanupErrors) == 0 {
				return cloneInitializeResponse(existing.Response), nil
			}
		}
		if len(cleanupErrors) != 0 {
			return nil, status.Error(
				codes.Internal,
				"save transfer and clean up losing initialization failed",
			)
		}
		return nil, mapError(err)
	}
	return cloneInitializeResponse(response), nil
}

// PresignParts generates a bounded multipart part batch.
func (service *TransferService) PresignParts(
	ctx context.Context,
	request *transferpb.PresignPartsRequest,
) (*transferpb.PresignPartsResponse, error) {
	record, err := service.loadAndAuthorize(
		ctx,
		OperationPresignParts,
		request.GetTransferId(),
	)
	if err != nil {
		return nil, err
	}
	if record.Strategy != transferpb.TransferStrategy_TRANSFER_STRATEGY_MULTIPART {
		return nil, status.Error(codes.FailedPrecondition, "transfer is not multipart")
	}
	partNumbers, err := service.authorizeParts(record, request.GetPartNumbers())
	if err != nil {
		return nil, err
	}
	parts, err := service.backend.PresignParts(
		ctx,
		record.ObjectID,
		record.UploadID,
		partNumbers,
	)
	if err != nil {
		return nil, mapBackendError("presign parts", err)
	}
	mapped, err := mapParts(parts)
	if err != nil {
		return nil, status.Error(codes.Internal, "encode presigned parts failed")
	}
	return &transferpb.PresignPartsResponse{Parts: mapped}, nil
}

// ListParts returns provider-observed committed multipart parts.
func (service *TransferService) ListParts(
	ctx context.Context,
	request *transferpb.ListPartsRequest,
) (*transferpb.ListPartsResponse, error) {
	record, err := service.loadAndAuthorize(
		ctx,
		OperationListParts,
		request.GetTransferId(),
	)
	if err != nil {
		return nil, err
	}
	if record.Strategy != transferpb.TransferStrategy_TRANSFER_STRATEGY_MULTIPART {
		return nil, status.Error(codes.FailedPrecondition, "transfer is not multipart")
	}
	parts, err := service.backend.ListParts(ctx, record.ObjectID, record.UploadID)
	if err != nil {
		return nil, mapBackendError("list parts", err)
	}
	return &transferpb.ListPartsResponse{Parts: mapUploadedParts(parts)}, nil
}

// CompleteTransfer commits a validated multipart manifest.
func (service *TransferService) CompleteTransfer(
	ctx context.Context,
	request *transferpb.CompleteTransferRequest,
) (*transferpb.CompleteTransferResponse, error) {
	record, err := service.loadAndAuthorize(
		ctx,
		OperationComplete,
		request.GetTransferId(),
	)
	if err != nil {
		return nil, err
	}
	if record.State == TransferStateCompleted {
		return &transferpb.CompleteTransferResponse{
			ObjectId:  record.ObjectID,
			VersionId: record.VersionID,
		}, nil
	}
	if record.Strategy == transferpb.TransferStrategy_TRANSFER_STRATEGY_SINGLE_PUT {
		if len(request.GetParts()) != 0 {
			return nil, status.Error(
				codes.InvalidArgument,
				"single-PUT completion must not include parts",
			)
		}
		record, err = service.claimCompletion(ctx, record)
		if err != nil {
			return nil, err
		}
		if err := service.activateEncryptionKey(ctx, record, ""); err != nil {
			return nil, err
		}
		record, err = service.transfers.Transition(
			ctx,
			record.ID,
			TransferStateCompleting,
			TransferStateCompleted,
			"",
		)
		if err != nil {
			return nil, status.Error(codes.Internal, "complete transfer state failed")
		}
		return &transferpb.CompleteTransferResponse{
			ObjectId: record.ObjectID,
		}, nil
	}
	if record.Strategy != transferpb.TransferStrategy_TRANSFER_STRATEGY_MULTIPART {
		return nil, status.Error(codes.FailedPrecondition, "transfer is not multipart")
	}
	parts := make([]protocol.UploadedPart, 0, len(request.GetParts()))
	for _, part := range request.GetParts() {
		parts = append(parts, protocol.UploadedPart{
			PartNumber: part.GetPartNumber(),
			ETag:       part.GetEtag(),
			Size:       part.GetSize(),
		})
	}
	if err := service.validateCompletionParts(record, parts); err != nil {
		return nil, err
	}
	record, err = service.claimCompletion(ctx, record)
	if err != nil {
		return nil, err
	}
	completion, err := service.backend.CompleteMultipart(
		ctx,
		record.ObjectID,
		record.UploadID,
		parts,
	)
	if err != nil {
		return nil, mapBackendError("complete multipart", err)
	}
	if err := service.activateEncryptionKey(
		ctx,
		record,
		completion.VersionID,
	); err != nil {
		return nil, err
	}
	record, err = service.transfers.Transition(
		ctx,
		record.ID,
		TransferStateCompleting,
		TransferStateCompleted,
		completion.VersionID,
	)
	if err != nil {
		return nil, status.Error(codes.Internal, "complete transfer state failed")
	}
	return &transferpb.CompleteTransferResponse{
		ObjectId:  completion.ObjectID,
		VersionId: completion.VersionID,
		Etag:      completion.ETag,
	}, nil
}

// AbortTransfer idempotently abandons multipart state.
func (service *TransferService) AbortTransfer(
	ctx context.Context,
	request *transferpb.AbortTransferRequest,
) (*transferpb.AbortTransferResponse, error) {
	record, err := service.loadAndAuthorize(
		ctx,
		OperationAbort,
		request.GetTransferId(),
	)
	if err != nil {
		return nil, err
	}
	switch record.State {
	case TransferStateCompleted:
		return nil, status.Error(
			codes.FailedPrecondition,
			"completed transfer cannot be aborted",
		)
	case TransferStateCompleting:
		return nil, status.Error(
			codes.FailedPrecondition,
			"transfer completion is in progress",
		)
	case TransferStateAborted:
		return &transferpb.AbortTransferResponse{Aborted: true}, nil
	case TransferStatePending:
		record, err = service.transfers.Transition(
			ctx,
			record.ID,
			TransferStatePending,
			TransferStateAborting,
			"",
		)
		if err != nil {
			return nil, status.Error(codes.Aborted, "transfer state changed during abort")
		}
	case TransferStateAborting:
	default:
		return nil, status.Error(codes.FailedPrecondition, "unknown transfer state")
	}
	if record.Strategy != transferpb.TransferStrategy_TRANSFER_STRATEGY_MULTIPART {
		if record.Encryption ==
			transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM {
			if err := service.keys.Delete(ctx, record.ID); err != nil {
				return nil, status.Error(codes.Internal, "delete encryption key failed")
			}
		}
		if _, err := service.transfers.Transition(
			ctx,
			record.ID,
			TransferStateAborting,
			TransferStateAborted,
			"",
		); err != nil {
			return nil, status.Error(codes.Internal, "persist transfer abort failed")
		}
		return &transferpb.AbortTransferResponse{Aborted: true}, nil
	}
	if err := service.backend.AbortMultipart(
		ctx,
		record.ObjectID,
		record.UploadID,
	); err != nil {
		return nil, mapBackendError("abort multipart", err)
	}
	if record.Encryption ==
		transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM {
		if err := service.keys.Delete(ctx, record.ID); err != nil {
			return nil, status.Error(codes.Internal, "delete encryption key failed")
		}
	}
	if _, err := service.transfers.Transition(
		ctx,
		record.ID,
		TransferStateAborting,
		TransferStateAborted,
		"",
	); err != nil {
		return nil, status.Error(codes.Internal, "persist transfer abort failed")
	}
	return &transferpb.AbortTransferResponse{Aborted: true}, nil
}

// RenewAuthorization replaces expired capabilities without changing transfer
// identity.
func (service *TransferService) RenewAuthorization(
	ctx context.Context,
	request *transferpb.RenewAuthorizationRequest,
) (*transferpb.RenewAuthorizationResponse, error) {
	record, err := service.loadAndAuthorize(
		ctx,
		OperationRenew,
		request.GetTransferId(),
	)
	if err != nil {
		return nil, err
	}
	switch request.GetTarget() {
	case transferpb.RenewalTarget_RENEWAL_TARGET_SINGLE_PUT:
		if record.Strategy != transferpb.TransferStrategy_TRANSFER_STRATEGY_SINGLE_PUT {
			return nil, status.Error(codes.FailedPrecondition, "transfer is not single PUT")
		}
		if record.State == TransferStateCompleted {
			return nil, status.Error(
				codes.FailedPrecondition,
				"completed upload capability cannot be renewed",
			)
		}
		if err := service.authorize(ctx, AuthorizationRequest{
			Operation:  OperationInitialize,
			ObjectID:   record.ObjectID,
			TransferID: record.ID,
		}); err != nil {
			return nil, mapError(err)
		}
		signed, err := service.backend.PresignPut(
			ctx,
			record.ObjectID,
			record.TransportSize,
			record.ContentType,
		)
		if err != nil {
			return nil, mapBackendError("renew PUT", err)
		}
		protoRequest, err := signedRequestToProto(signed, protocol.MethodPut)
		if err != nil {
			return nil, status.Error(codes.Internal, "encode renewed request failed")
		}
		return &transferpb.RenewAuthorizationResponse{
			TransferId: record.ID,
			Authorization: &transferpb.RenewAuthorizationResponse_Request{
				Request: protoRequest,
			},
		}, nil
	case transferpb.RenewalTarget_RENEWAL_TARGET_MULTIPART_PARTS:
		if record.Strategy != transferpb.TransferStrategy_TRANSFER_STRATEGY_MULTIPART {
			return nil, status.Error(codes.FailedPrecondition, "transfer is not multipart")
		}
		if record.State != TransferStatePending {
			return nil, status.Error(
				codes.FailedPrecondition,
				"multipart transfer is no longer accepting parts",
			)
		}
		if err := service.authorize(ctx, AuthorizationRequest{
			Operation:  OperationPresignParts,
			ObjectID:   record.ObjectID,
			TransferID: record.ID,
		}); err != nil {
			return nil, mapError(err)
		}
		parts, err := service.authorizeParts(record, request.GetPartNumbers())
		if err != nil {
			return nil, err
		}
		backendParts, err := service.backend.PresignParts(
			ctx,
			record.ObjectID,
			record.UploadID,
			parts,
		)
		if err != nil {
			return nil, mapBackendError("renew parts", err)
		}
		mapped, err := mapParts(backendParts)
		if err != nil {
			return nil, status.Error(codes.Internal, "encode renewed parts failed")
		}
		return &transferpb.RenewAuthorizationResponse{
			TransferId: record.ID,
			Authorization: &transferpb.RenewAuthorizationResponse_Parts{
				Parts: &transferpb.PresignPartsResponse{Parts: mapped},
			},
		}, nil
	case transferpb.RenewalTarget_RENEWAL_TARGET_DOWNLOAD:
		if record.State != TransferStateCompleted || record.VersionID == "" {
			return nil, status.Error(
				codes.FailedPrecondition,
				"download renewal requires a completed versioned transfer",
			)
		}
		if err := service.authorize(ctx, AuthorizationRequest{
			Operation:  OperationDownload,
			ObjectID:   record.ObjectID,
			TransferID: record.ID,
		}); err != nil {
			return nil, mapError(err)
		}
		signed, err := service.backend.PresignGet(
			ctx,
			record.ObjectID,
			record.VersionID,
		)
		if err != nil {
			return nil, mapBackendError("renew download", err)
		}
		protoRequest, err := signedRequestToProto(signed, protocol.MethodGet)
		if err != nil {
			return nil, status.Error(codes.Internal, "encode renewed request failed")
		}
		return &transferpb.RenewAuthorizationResponse{
			TransferId: record.ID,
			Authorization: &transferpb.RenewAuthorizationResponse_Request{
				Request: protoRequest,
			},
		}, nil
	default:
		return nil, status.Error(codes.InvalidArgument, "unknown renewal target")
	}
}

// AuthorizeDownload authorizes a direct GET and retrieves the matching
// encryption key through the backend-owned key store.
func (service *TransferService) AuthorizeDownload(
	ctx context.Context,
	request *transferpb.AuthorizeDownloadRequest,
) (*transferpb.AuthorizeDownloadResponse, error) {
	if err := protocol.ValidateUploadIntent(
		protocol.UploadIntent{
			ClientTransferID: request.GetClientTransferId(),
			ObjectID:         request.GetObjectId(),
			Encryption:       protocol.AlgorithmNone,
		},
		protocol.Limits{
			MaxObjectSize: service.config.MaximumObjectSize,
		},
	); err != nil {
		return nil, status.Error(codes.InvalidArgument, "invalid download intent")
	}
	if err := service.authorize(ctx, AuthorizationRequest{
		Operation: OperationDownload,
		ObjectID:  request.GetObjectId(),
	}); err != nil {
		return nil, mapError(err)
	}
	signed, err := service.backend.PresignGet(
		ctx,
		request.GetObjectId(),
		request.GetVersionId(),
	)
	if err != nil {
		return nil, mapBackendError("authorize download", err)
	}
	protoRequest, err := signedRequestToProto(signed, protocol.MethodGet)
	if err != nil {
		return nil, status.Error(codes.Internal, "encode download request failed")
	}
	transferID, err := newID()
	if err != nil {
		return nil, status.Error(codes.Internal, "generate transfer ID failed")
	}
	response := &transferpb.AuthorizeDownloadResponse{
		TransferId: transferID,
		Request:    protoRequest,
		VersionId:  request.GetVersionId(),
	}
	key, found, err := service.keys.LoadObject(
		ctx,
		request.GetObjectId(),
		request.GetVersionId(),
	)
	if err != nil {
		return nil, status.Error(codes.Internal, "load encryption key failed")
	}
	if found {
		response.Encryption = encryptionToProto(key)
	}
	return response, nil
}

// Register registers the service with a gRPC server.
func (service *TransferService) Register(server grpc.ServiceRegistrar) {
	transferpb.RegisterTransferServiceServer(server, service)
}

func (service *TransferService) authorizationKey(
	algorithm transferpb.EncryptionAlgorithm,
	plaintextSize *uint64,
) (EncryptionKey, *uint64, error) {
	if algorithm == transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE {
		return EncryptionKey{}, copyUint64Pointer(plaintextSize), nil
	}
	key := make([]byte, 32)
	contextID := make([]byte, 16)
	if _, err := rand.Read(key); err != nil {
		return EncryptionKey{}, nil, fmt.Errorf("generate encryption key: %w", err)
	}
	if _, err := rand.Read(contextID); err != nil {
		return EncryptionKey{}, nil, fmt.Errorf("generate encryption context: %w", err)
	}
	record := EncryptionKey{
		Algorithm: algorithm,
		Key:       key,
		ContextID: contextID,
		ChunkSize: uint32(service.config.EncryptionChunkSize),
	}
	if plaintextSize == nil {
		return record, nil, nil
	}
	size, err := encryption.EncryptedSize(
		*plaintextSize,
		service.config.EncryptionChunkSize,
	)
	if err != nil {
		return EncryptionKey{}, nil, err
	}
	return record, &size, nil
}

func (service *TransferService) loadAndAuthorize(
	ctx context.Context,
	operation Operation,
	transferID string,
) (TransferRecord, error) {
	record, found, err := service.transfers.Load(ctx, transferID)
	if err != nil {
		return TransferRecord{}, status.Error(codes.Internal, "load transfer failed")
	}
	if !found {
		return TransferRecord{}, status.Error(codes.NotFound, "transfer not found")
	}
	if err := service.authorize(ctx, AuthorizationRequest{
		Operation:  operation,
		ObjectID:   record.ObjectID,
		TransferID: transferID,
	}); err != nil {
		return TransferRecord{}, mapError(err)
	}
	return record, nil
}

func (service *TransferService) activateEncryptionKey(
	ctx context.Context,
	record TransferRecord,
	versionID string,
) error {
	if record.Encryption != transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM {
		return nil
	}
	if err := service.keys.Activate(ctx, record.ID, versionID); err != nil {
		return status.Error(codes.Internal, "activate encryption key failed")
	}
	return nil
}

func (service *TransferService) claimCompletion(
	ctx context.Context,
	record TransferRecord,
) (TransferRecord, error) {
	switch record.State {
	case TransferStateCompleting:
		return record, nil
	case TransferStatePending:
		record, err := service.transfers.Transition(
			ctx,
			record.ID,
			TransferStatePending,
			TransferStateCompleting,
			"",
		)
		if err != nil {
			return TransferRecord{}, status.Error(
				codes.Aborted,
				"transfer state changed during completion",
			)
		}
		return record, nil
	case TransferStateCompleted:
		return record, nil
	case TransferStateAborting, TransferStateAborted:
		return TransferRecord{}, status.Error(
			codes.FailedPrecondition,
			"transfer is aborting or aborted",
		)
	default:
		return TransferRecord{}, status.Error(
			codes.FailedPrecondition,
			"transfer has an invalid state",
		)
	}
}

func (service *TransferService) authorize(
	ctx context.Context,
	request AuthorizationRequest,
) error {
	return service.authorizer.Authorize(ctx, request)
}

func uploadIntent(
	request *transferpb.InitializeTransferRequest,
	config Config,
) (protocol.UploadIntent, transferpb.EncryptionAlgorithm, error) {
	if request == nil {
		return protocol.UploadIntent{}, 0, fmt.Errorf("initialize request is required")
	}
	algorithm, err := protocolAlgorithm(request.GetEncryptionAlgorithm())
	if err != nil {
		return protocol.UploadIntent{}, 0, err
	}
	partSize := request.GetPreferredPartSize()
	maxPartCount := request.GetMaximumPartCount()
	if partSize == 0 {
		partSize = config.DefaultPartSize
	}
	if maxPartCount == 0 {
		maxPartCount = config.MaximumPartCount
	}
	intent := protocol.UploadIntent{
		ClientTransferID:  request.GetClientTransferId(),
		ObjectID:          request.GetObjectId(),
		PlaintextSize:     copyUint64Pointer(request.PlaintextSize),
		ContentType:       request.GetContentType(),
		Encryption:        algorithm,
		PreferredPartSize: partSize,
		MaximumPartCount:  maxPartCount,
	}
	if err := protocol.ValidateUploadIntent(intent, protocol.Limits{
		MaxObjectSize:      config.MaximumObjectSize,
		MaxPartCount:       config.MaximumPartCount,
		MaxIdentifierBytes: 200,
	}); err != nil {
		return protocol.UploadIntent{}, 0, err
	}
	return intent, request.GetEncryptionAlgorithm(), nil
}

func protocolAlgorithm(
	algorithm transferpb.EncryptionAlgorithm,
) (protocol.Algorithm, error) {
	switch algorithm {
	case transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_NONE:
		return protocol.AlgorithmNone, nil
	case transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM:
		return protocol.AlgorithmAES256GCM, nil
	default:
		return protocol.AlgorithmUnspecified, fmt.Errorf("encryption algorithm is invalid")
	}
}

func sameInitialization(
	record TransferRecord,
	intent protocol.UploadIntent,
	algorithm transferpb.EncryptionAlgorithm,
) bool {
	if record.ObjectID != intent.ObjectID ||
		record.Encryption != algorithm ||
		record.ContentType != intent.ContentType ||
		record.RequestedPartSize != intent.PreferredPartSize ||
		record.RequestedMaximumParts != intent.MaximumPartCount {
		return false
	}
	if record.PlaintextSize == nil || intent.PlaintextSize == nil {
		return record.PlaintextSize == nil && intent.PlaintextSize == nil
	}
	return *record.PlaintextSize == *intent.PlaintextSize
}

func initialPartNumbers(
	size *uint64,
	upload signing.MultipartUpload,
	maximum uint32,
) []uint32 {
	count := uint64(upload.MaximumPartCount)
	if size != nil {
		count = sizePartCount(*size, upload.PartSize)
	}
	if count == 0 {
		count = 1
	}
	if count > uint64(upload.MaximumPartCount) {
		count = uint64(upload.MaximumPartCount)
	}
	parts := make([]uint32, 0, count)
	for index := uint64(1); index <= count && len(parts) < int(maximum); index++ {
		parts = append(parts, uint32(index))
	}
	return parts
}

func (service *TransferService) authorizeParts(
	record TransferRecord,
	requested []uint32,
) ([]uint32, error) {
	if len(requested) == 0 || len(requested) > 1000 {
		return nil, status.Error(codes.InvalidArgument, "invalid part batch size")
	}
	maximum := uint64(record.MaximumPartCount)
	if record.TransportSize != nil {
		maximum = sizePartCount(*record.TransportSize, record.PartSize)
	}
	seen := map[uint32]struct{}{}
	parts := append([]uint32{}, requested...)
	for _, partNumber := range parts {
		if partNumber == 0 || uint64(partNumber) > maximum {
			return nil, status.Error(
				codes.InvalidArgument,
				"part number is outside the initialized transfer",
			)
		}
		if _, duplicate := seen[partNumber]; duplicate {
			return nil, status.Error(codes.InvalidArgument, "duplicate part number")
		}
		seen[partNumber] = struct{}{}
	}
	return parts, nil
}

func (service *TransferService) validateCompletionParts(
	record TransferRecord,
	parts []protocol.UploadedPart,
) error {
	limits := protocol.Limits{
		MaxObjectSize: service.config.MaximumObjectSize,
		MaxPartCount:  record.MaximumPartCount,
	}
	if err := protocol.ValidatePartManifest(parts, limits); err != nil {
		return status.Error(codes.InvalidArgument, err.Error())
	}
	if record.TransportSize == nil {
		return nil
	}
	expectedParts := sizePartCount(*record.TransportSize, record.PartSize)
	if uint64(len(parts)) != expectedParts {
		return status.Error(
			codes.InvalidArgument,
			"completion part count does not match transfer size",
		)
	}
	var total uint64
	for index, part := range parts {
		if part.PartNumber != uint32(index+1) {
			return status.Error(
				codes.InvalidArgument,
				"completion part sequence is not contiguous",
			)
		}
		if total > math.MaxUint64-part.Size {
			return status.Error(codes.InvalidArgument, "completion size overflows")
		}
		total += part.Size
	}
	if total != *record.TransportSize {
		return status.Error(
			codes.InvalidArgument,
			"completion size does not match initialized transfer",
		)
	}
	return nil
}

func sizePartCount(size, partSize uint64) uint64 {
	count := size / partSize
	if size%partSize != 0 {
		count++
	}
	return count
}

func mapParts(
	parts []signing.PartAuthorization,
) ([]*transferpb.UploadPartAuthorization, error) {
	result := make([]*transferpb.UploadPartAuthorization, 0, len(parts))
	for _, part := range parts {
		signed, err := signedRequestToProto(part.Request, protocol.MethodPut)
		if err != nil {
			return nil, err
		}
		result = append(result, &transferpb.UploadPartAuthorization{
			PartNumber: part.PartNumber,
			Request:    signed,
		})
	}
	return result, nil
}

func mapUploadedParts(parts []protocol.UploadedPart) []*transferpb.UploadedPart {
	result := make([]*transferpb.UploadedPart, 0, len(parts))
	for _, part := range parts {
		result = append(result, &transferpb.UploadedPart{
			PartNumber: part.PartNumber,
			Etag:       part.ETag,
			Size:       part.Size,
		})
	}
	return result
}

func signedRequestToProto(
	request protocol.SignedRequest,
	expectedMethod protocol.Method,
) (*transferpb.SignedRequest, error) {
	if request.Method != expectedMethod {
		return nil, fmt.Errorf("unexpected presigned HTTP method")
	}
	expiresAt := timestamppb.New(request.ExpiresAt)
	if err := expiresAt.CheckValid(); err != nil {
		return nil, err
	}
	headers := make([]*transferpb.HttpHeader, 0, len(request.Headers))
	for _, header := range request.Headers {
		headers = append(headers, &transferpb.HttpHeader{
			Name:  header.Name,
			Value: header.Value,
		})
	}
	method, err := protoMethod(request.Method)
	if err != nil {
		return nil, err
	}
	return &transferpb.SignedRequest{
		Url:       request.URL,
		Method:    method,
		Headers:   headers,
		ExpiresAt: expiresAt,
	}, nil
}

func protoMethod(method protocol.Method) (transferpb.HttpMethod, error) {
	switch method {
	case protocol.MethodGet:
		return transferpb.HttpMethod_HTTP_METHOD_GET, nil
	case protocol.MethodPut:
		return transferpb.HttpMethod_HTTP_METHOD_PUT, nil
	default:
		return transferpb.HttpMethod_HTTP_METHOD_UNSPECIFIED, fmt.Errorf(
			"unsupported HTTP method",
		)
	}
}

func encryptionToProto(key EncryptionKey) *transferpb.EncryptionAuthorization {
	return &transferpb.EncryptionAuthorization{
		Algorithm: key.Algorithm,
		Key:       append([]byte{}, key.Key...),
		ContextId: append([]byte{}, key.ContextID...),
		ChunkSize: key.ChunkSize,
	}
}

func cloneInitializeResponse(
	response *transferpb.InitializeTransferResponse,
) *transferpb.InitializeTransferResponse {
	if response == nil {
		return nil
	}
	return proto.Clone(response).(*transferpb.InitializeTransferResponse)
}

func mapError(err error) error {
	switch {
	case errors.Is(err, ErrPermissionDenied):
		return status.Error(codes.PermissionDenied, "permission denied")
	case errors.Is(err, ErrNotFound):
		return status.Error(codes.NotFound, "resource not found")
	case errors.Is(err, ErrConflict):
		return status.Error(codes.AlreadyExists, "request conflicts with existing state")
	default:
		var validation *protocol.ValidationError
		if errors.As(err, &validation) {
			return status.Error(codes.InvalidArgument, validation.Error())
		}
		return status.Error(codes.Internal, "operation failed")
	}
}

func mapBackendError(operation string, err error) error {
	return status.Errorf(codes.Internal, "%s failed", operation)
}

func newID() (string, error) {
	value := make([]byte, 16)
	if _, err := rand.Read(value); err != nil {
		return "", err
	}
	return hex.EncodeToString(value), nil
}

func copyUint64Pointer(value *uint64) *uint64 {
	if value == nil {
		return nil
	}
	copied := *value
	return &copied
}

func isNilInterface(value any) bool {
	if value == nil {
		return true
	}
	reflected := reflect.ValueOf(value)
	switch reflected.Kind() {
	case reflect.Chan,
		reflect.Func,
		reflect.Interface,
		reflect.Map,
		reflect.Pointer,
		reflect.Slice:
		return reflected.IsNil()
	default:
		return false
	}
}
