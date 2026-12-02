package signing

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"math"
	"net"
	"net/url"
	"reflect"
	"sort"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/aws/aws-sdk-go-v2/aws"
	v4 "github.com/aws/aws-sdk-go-v2/aws/signer/v4"
	"github.com/aws/aws-sdk-go-v2/credentials"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/aws/aws-sdk-go-v2/service/s3/types"
	"github.com/aws/smithy-go"

	"github.com/portsocial/s3transfer/go/protocol"
)

const (
	maximumPartBatch    = 1000
	minimumPartSize     = 5 * 1024 * 1024
	maximumPartSize     = 5 * 1024 * 1024 * 1024
	maximumPartCount    = 10_000
	maximumSinglePut    = 5 * 1024 * 1024 * 1024
	maximumMultipart    = 5 * 1024 * 1024 * 1024 * 1024
	transferMetadataKey = "s3transfer-upload-reconciliation"
	emptySHA256Base64   = "47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU="
)

// S3Client is the provider-neutral subset of the AWS S3 client used for
// multipart lifecycle operations.
type S3Client interface {
	CreateMultipartUpload(
		context.Context,
		*s3.CreateMultipartUploadInput,
		...func(*s3.Options),
	) (*s3.CreateMultipartUploadOutput, error)
	ListParts(
		context.Context,
		*s3.ListPartsInput,
		...func(*s3.Options),
	) (*s3.ListPartsOutput, error)
	CompleteMultipartUpload(
		context.Context,
		*s3.CompleteMultipartUploadInput,
		...func(*s3.Options),
	) (*s3.CompleteMultipartUploadOutput, error)
	AbortMultipartUpload(
		context.Context,
		*s3.AbortMultipartUploadInput,
		...func(*s3.Options),
	) (*s3.AbortMultipartUploadOutput, error)
	HeadObject(
		context.Context,
		*s3.HeadObjectInput,
		...func(*s3.Options),
	) (*s3.HeadObjectOutput, error)
}

// Presigner is the AWS SDK presigning capability consumed by the service.
type Presigner interface {
	PresignPutObject(
		context.Context,
		*s3.PutObjectInput,
		...func(*s3.PresignOptions),
	) (*v4.PresignedHTTPRequest, error)
	PresignGetObject(
		context.Context,
		*s3.GetObjectInput,
		...func(*s3.PresignOptions),
	) (*v4.PresignedHTTPRequest, error)
	PresignUploadPart(
		context.Context,
		*s3.UploadPartInput,
		...func(*s3.PresignOptions),
	) (*v4.PresignedHTTPRequest, error)
}

// Config controls backend signing and multipart limits.
type Config struct {
	Bucket            string
	Lease             time.Duration
	PartSize          uint64
	MaximumPartCount  uint32
	MaximumObjectSize uint64
	EndpointPolicy    protocol.EndpointPolicy
	Now               func() time.Time
	StateStore        TransferStateStore
}

// Service creates opaque presigned capabilities and coordinates multipart
// lifecycle operations.
type Service struct {
	client    S3Client
	presigner Presigner
	config    Config
	state     TransferStateStore
}

// MultipartUpload is backend-owned multipart state.
type MultipartUpload struct {
	UploadID         string
	ObjectID         string
	PartSize         uint64
	MaximumPartCount uint32
}

// PartAuthorization binds one S3 part number to a presigned PUT.
type PartAuthorization struct {
	PartNumber uint32
	Request    protocol.SignedRequest
}

// Completion is the provider identity returned after multipart completion.
type Completion struct {
	ObjectID  string
	ETag      string
	VersionID string
}

// ClientConfig constructs an AWS SDK v2 client for a configured S3-compatible
// endpoint. Credentials are backend-only.
type ClientConfig struct {
	Endpoint              string
	Region                string
	AccessKeyID           string
	SecretKey             string
	UsePathStyle          bool
	AllowInsecureLoopback bool
}

// NewService validates dependencies and signing policy.
func NewService(client S3Client, presigner Presigner, config Config) (*Service, error) {
	if isNilInterface(client) {
		return nil, fmt.Errorf("new signing service: S3 client is required")
	}
	if isNilInterface(presigner) {
		return nil, fmt.Errorf("new signing service: presigner is required")
	}
	if config.Bucket == "" || !utf8.ValidString(config.Bucket) {
		return nil, fmt.Errorf("new signing service: bucket is required")
	}
	if config.Lease <= 0 {
		return nil, fmt.Errorf("new signing service: lease must be positive")
	}
	if config.PartSize < minimumPartSize || config.PartSize > maximumPartSize {
		return nil, fmt.Errorf("new signing service: part size is outside S3 limits")
	}
	if config.MaximumPartCount == 0 || config.MaximumPartCount > maximumPartCount {
		return nil, fmt.Errorf("new signing service: part count is outside S3 limits")
	}
	if config.MaximumObjectSize == 0 {
		return nil, fmt.Errorf("new signing service: maximum object size is required")
	}
	if config.Now == nil {
		config.Now = time.Now
	}
	if isNilInterface(config.StateStore) {
		return nil, fmt.Errorf("new signing service: state store is required")
	}
	return &Service{
		client:    client,
		presigner: presigner,
		config:    config,
		state:     config.StateStore,
	}, nil
}

// NewSDKClient constructs an SDK client and presigner for an S3-compatible
// endpoint with automatic checksum headers limited to required operations.
func NewSDKClient(config ClientConfig) (*s3.Client, *s3.PresignClient, error) {
	if err := validateClientConfig(config); err != nil {
		return nil, nil, err
	}

	awsConfig := aws.Config{
		Region: config.Region,
		Credentials: credentials.NewStaticCredentialsProvider(
			config.AccessKeyID,
			config.SecretKey,
			"",
		),
		RequestChecksumCalculation: aws.RequestChecksumCalculationWhenRequired,
	}
	client := s3.NewFromConfig(
		awsConfig,
		func(options *s3.Options) {
			options.BaseEndpoint = aws.String(config.Endpoint)
			options.UsePathStyle = true
			options.RequestChecksumCalculation =
				aws.RequestChecksumCalculationWhenRequired
		},
	)
	return client, s3.NewPresignClient(client), nil
}

// PresignPut authorizes one direct object PUT.
func (service *Service) PresignPut(
	ctx context.Context,
	objectID string,
	size *uint64,
	contentType string,
) (protocol.SignedRequest, error) {
	if err := validateObjectID(objectID); err != nil {
		return protocol.SignedRequest{}, err
	}
	if size == nil {
		return protocol.SignedRequest{}, fmt.Errorf(
			"presign put: known size is required for a single request",
		)
	}
	maximumSize := minUint64(service.config.MaximumObjectSize, maximumSinglePut)
	if *size > maximumSize {
		return protocol.SignedRequest{}, fmt.Errorf(
			"presign put: object size exceeds configured limit",
		)
	}

	input := &s3.PutObjectInput{
		Bucket:      aws.String(service.config.Bucket),
		Key:         aws.String(objectID),
		ContentType: optionalString(contentType),
	}
	if *size > math.MaxInt64 {
		return protocol.SignedRequest{}, fmt.Errorf(
			"presign put: object size exceeds int64",
		)
	}
	input.ContentLength = aws.Int64(int64(*size))
	if *size == 0 {
		input.ChecksumSHA256 = aws.String(emptySHA256Base64)
	}

	presigned, err := service.presigner.PresignPutObject(
		ctx,
		input,
		service.presignOptions,
	)
	if err != nil {
		return protocol.SignedRequest{}, fmt.Errorf("presign put: %w", err)
	}
	return service.convertPresigned(presigned, protocol.MethodPut)
}

// PresignGet authorizes one direct object GET.
func (service *Service) PresignGet(
	ctx context.Context,
	objectID string,
	versionID string,
) (protocol.SignedRequest, error) {
	if err := validateObjectID(objectID); err != nil {
		return protocol.SignedRequest{}, err
	}
	presigned, err := service.presigner.PresignGetObject(
		ctx,
		&s3.GetObjectInput{
			Bucket:    aws.String(service.config.Bucket),
			Key:       aws.String(objectID),
			VersionId: optionalString(versionID),
		},
		service.presignOptions,
	)
	if err != nil {
		return protocol.SignedRequest{}, fmt.Errorf("presign get: %w", err)
	}
	return service.convertPresigned(presigned, protocol.MethodGet)
}

// CreateMultipart creates provider multipart state after protocol validation.
func (service *Service) CreateMultipart(
	ctx context.Context,
	intent protocol.UploadIntent,
) (MultipartUpload, error) {
	limits := protocol.Limits{
		MaxObjectSize:      minUint64(service.config.MaximumObjectSize, maximumMultipart),
		MaxPartCount:       service.config.MaximumPartCount,
		MaxIdentifierBytes: 200,
	}
	if err := protocol.ValidateUploadIntent(intent, limits); err != nil {
		return MultipartUpload{}, fmt.Errorf("create multipart: %w", err)
	}
	reconciliationID, err := newReconciliationID()
	if err != nil {
		return MultipartUpload{}, fmt.Errorf(
			"create multipart reconciliation identity: %w",
			err,
		)
	}

	output, err := service.client.CreateMultipartUpload(
		ctx,
		&s3.CreateMultipartUploadInput{
			Bucket:      aws.String(service.config.Bucket),
			Key:         aws.String(intent.ObjectID),
			ContentType: optionalString(intent.ContentType),
			Metadata: map[string]string{
				transferMetadataKey: reconciliationID,
			},
		},
	)
	if err != nil {
		return MultipartUpload{}, fmt.Errorf("create multipart upload: %w", err)
	}
	if output == nil {
		return MultipartUpload{}, fmt.Errorf("create multipart upload: provider returned no response")
	}
	uploadID := aws.ToString(output.UploadId)
	if uploadID == "" {
		return MultipartUpload{}, fmt.Errorf("create multipart upload: provider returned no upload ID")
	}

	maximumPartCount := service.config.MaximumPartCount
	if intent.MaximumPartCount > 0 && intent.MaximumPartCount < maximumPartCount {
		maximumPartCount = intent.MaximumPartCount
	}
	state := UploadState{
		UploadID:         uploadID,
		ObjectID:         intent.ObjectID,
		ClientTransferID: intent.ClientTransferID,
		ReconciliationID: reconciliationID,
		MaximumPartCount: maximumPartCount,
	}
	if err := service.state.SaveUpload(ctx, state); err != nil {
		_, abortErr := service.client.AbortMultipartUpload(
			context.WithoutCancel(ctx),
			&s3.AbortMultipartUploadInput{
				Bucket:   aws.String(service.config.Bucket),
				Key:      aws.String(intent.ObjectID),
				UploadId: aws.String(uploadID),
			},
		)
		return MultipartUpload{}, fmt.Errorf(
			"persist upload state: %w",
			errors.Join(err, abortErr),
		)
	}

	return MultipartUpload{
		UploadID:         uploadID,
		ObjectID:         intent.ObjectID,
		PartSize:         service.config.PartSize,
		MaximumPartCount: maximumPartCount,
	}, nil
}

// PresignParts signs an ordered, bounded batch of explicit part numbers.
func (service *Service) PresignParts(
	ctx context.Context,
	objectID string,
	uploadID string,
	partNumbers []uint32,
) ([]PartAuthorization, error) {
	if err := validateObjectID(objectID); err != nil {
		return nil, err
	}
	if uploadID == "" {
		return nil, fmt.Errorf("presign parts: upload ID is required")
	}
	if len(partNumbers) == 0 || len(partNumbers) > maximumPartBatch {
		return nil, fmt.Errorf("presign parts: batch count is outside the supported range")
	}
	uploadState, err := service.loadUpload(ctx, objectID, uploadID)
	if err != nil {
		return nil, fmt.Errorf("presign parts: %w", err)
	}

	seen := make(map[uint32]struct{}, len(partNumbers))
	parts := make([]PartAuthorization, 0, len(partNumbers))
	for _, partNumber := range partNumbers {
		if partNumber == 0 || partNumber > uploadState.MaximumPartCount {
			return nil, fmt.Errorf(
				"presign parts: part number %d is outside the configured range",
				partNumber,
			)
		}
		if _, duplicate := seen[partNumber]; duplicate {
			return nil, fmt.Errorf("presign parts: duplicate part number %d", partNumber)
		}
		seen[partNumber] = struct{}{}

		presigned, err := service.presigner.PresignUploadPart(
			ctx,
			&s3.UploadPartInput{
				Bucket:     aws.String(service.config.Bucket),
				Key:        aws.String(objectID),
				PartNumber: aws.Int32(int32(partNumber)),
				UploadId:   aws.String(uploadID),
			},
			service.presignOptions,
		)
		if err != nil {
			return nil, fmt.Errorf("presign part %d: %w", partNumber, err)
		}
		request, err := service.convertPresigned(presigned, protocol.MethodPut)
		if err != nil {
			return nil, fmt.Errorf("presign part %d: %w", partNumber, err)
		}
		parts = append(parts, PartAuthorization{
			PartNumber: partNumber,
			Request:    request,
		})
	}
	return parts, nil
}

// ListParts resolves all provider-accepted multipart parts.
func (service *Service) ListParts(
	ctx context.Context,
	objectID string,
	uploadID string,
) ([]protocol.UploadedPart, error) {
	if err := validateObjectID(objectID); err != nil {
		return nil, err
	}
	if uploadID == "" {
		return nil, fmt.Errorf("list parts: upload ID is required")
	}
	uploadState, err := service.loadUpload(ctx, objectID, uploadID)
	if err != nil {
		return nil, fmt.Errorf("list parts: %w", err)
	}

	parts := []protocol.UploadedPart{}
	var marker *string
	seenMarkers := map[uint64]struct{}{}
	maximumPartCount := uploadState.MaximumPartCount
	pageCount := 0
	previousPartNumber := uint32(0)
	for {
		pageCount++
		if pageCount > int(maximumPartCount) {
			return nil, fmt.Errorf("list parts: pagination exceeded the part limit")
		}
		output, err := service.client.ListParts(
			ctx,
			&s3.ListPartsInput{
				Bucket:           aws.String(service.config.Bucket),
				Key:              aws.String(objectID),
				UploadId:         aws.String(uploadID),
				PartNumberMarker: marker,
			},
		)
		if err != nil {
			return nil, fmt.Errorf("list parts: %w", err)
		}
		if output == nil {
			return nil, fmt.Errorf("list parts: provider returned no response")
		}
		pageLastPart := uint32(0)
		for _, part := range output.Parts {
			if part.PartNumber == nil || *part.PartNumber <= 0 {
				return nil, fmt.Errorf("list parts: provider returned an invalid part number")
			}
			if part.ETag == nil || *part.ETag == "" {
				return nil, fmt.Errorf("list parts: provider returned no ETag")
			}
			if part.Size == nil || *part.Size <= 0 ||
				*part.Size > maximumPartSize {
				return nil, fmt.Errorf("list parts: provider returned an invalid part size")
			}
			partNumber := uint32(*part.PartNumber)
			if partNumber <= previousPartNumber {
				return nil, fmt.Errorf("list parts: provider part order did not advance")
			}
			previousPartNumber = partNumber
			pageLastPart = partNumber
			parts = append(parts, protocol.UploadedPart{
				PartNumber: partNumber,
				ETag:       *part.ETag,
				Size:       uint64(*part.Size),
			})
			if uint64(len(parts)) > uint64(maximumPartCount) {
				return nil, fmt.Errorf("list parts: provider exceeded the part limit")
			}
		}
		if !aws.ToBool(output.IsTruncated) {
			break
		}
		nextMarker := aws.ToString(output.NextPartNumberMarker)
		if nextMarker == "" {
			return nil, fmt.Errorf("list parts: truncated response has no continuation marker")
		}
		nextMarkerValue, err := strconv.ParseUint(nextMarker, 10, 32)
		if err != nil {
			return nil, fmt.Errorf("list parts: invalid continuation marker")
		}
		if nextMarkerValue > uint64(maximumPartCount) ||
			pageLastPart == 0 ||
			nextMarkerValue != uint64(pageLastPart) {
			return nil, fmt.Errorf(
				"list parts: continuation marker does not match the returned page",
			)
		}
		if _, duplicate := seenMarkers[nextMarkerValue]; duplicate {
			return nil, fmt.Errorf("list parts: provider repeated continuation marker")
		}
		if marker != nil {
			previousMarker, err := strconv.ParseUint(*marker, 10, 32)
			if err != nil || nextMarkerValue <= previousMarker {
				return nil, fmt.Errorf("list parts: continuation marker did not advance")
			}
		}
		seenMarkers[nextMarkerValue] = struct{}{}
		marker = aws.String(nextMarker)
	}

	sort.Slice(parts, func(left, right int) bool {
		return parts[left].PartNumber < parts[right].PartNumber
	})
	limits := protocol.Limits{
		MaxObjectSize: minUint64(service.config.MaximumObjectSize, maximumMultipart),
		MaxPartCount:  maximumPartCount,
	}
	if len(parts) > 0 {
		if err := protocol.ValidatePartManifest(parts, limits); err != nil {
			return nil, fmt.Errorf("list parts: provider manifest: %w", err)
		}
	}
	return parts, nil
}

// CompleteMultipart commits a validated ordered manifest.
func (service *Service) CompleteMultipart(
	ctx context.Context,
	objectID string,
	uploadID string,
	parts []protocol.UploadedPart,
) (Completion, error) {
	if err := validateObjectID(objectID); err != nil {
		return Completion{}, err
	}
	if uploadID == "" {
		return Completion{}, fmt.Errorf("complete multipart: upload ID is required")
	}
	uploadState, err := service.loadUpload(ctx, objectID, uploadID)
	if err != nil {
		return Completion{}, fmt.Errorf("complete multipart: %w", err)
	}
	limits := protocol.Limits{
		MaxObjectSize: minUint64(service.config.MaximumObjectSize, maximumMultipart),
		MaxPartCount:  uploadState.MaximumPartCount,
	}
	if err := protocol.ValidatePartManifest(parts, limits); err != nil {
		return Completion{}, fmt.Errorf("complete multipart: %w", err)
	}

	fingerprint, expectedSize := completionFingerprint(objectID, uploadID, parts)
	existing, found, err := service.state.LoadCompletion(ctx, uploadID)
	if err != nil {
		return Completion{}, fmt.Errorf("load completion: %w", err)
	}
	providerValidated := false
	if found {
		if existing.Fingerprint != fingerprint {
			return Completion{}, fmt.Errorf(
				"complete multipart: idempotency key reused with a different manifest",
			)
		}
		if existing.Completed {
			return existing.Completion, nil
		}
		providerValidated = existing.ProviderValidated
	}
	if !providerValidated {
		providerParts, err := service.ListParts(ctx, objectID, uploadID)
		if err != nil {
			return Completion{}, fmt.Errorf(
				"complete multipart: verify provider parts: %w",
				err,
			)
		}
		if err := comparePartManifests(parts, providerParts); err != nil {
			return Completion{}, fmt.Errorf(
				"complete multipart: manifest differs from provider state: %w",
				err,
			)
		}
	}

	claim, err := service.state.ClaimCompletion(ctx, uploadID, fingerprint)
	if err != nil {
		return Completion{}, fmt.Errorf("claim completion: %w", err)
	}
	if claim.Completed {
		return claim.Completion, nil
	}
	if !providerValidated {
		if err := service.state.MarkProviderValidated(
			ctx,
			uploadID,
			fingerprint,
		); err != nil {
			return Completion{}, fmt.Errorf(
				"complete multipart: persist provider verification: %w",
				err,
			)
		}
	}

	completedParts := make([]types.CompletedPart, 0, len(parts))
	for _, part := range parts {
		completedParts = append(completedParts, types.CompletedPart{
			PartNumber: aws.Int32(int32(part.PartNumber)),
			ETag:       aws.String(part.ETag),
		})
	}

	output, err := service.client.CompleteMultipartUpload(
		ctx,
		&s3.CompleteMultipartUploadInput{
			Bucket:   aws.String(service.config.Bucket),
			Key:      aws.String(objectID),
			UploadId: aws.String(uploadID),
			MultipartUpload: &types.CompletedMultipartUpload{
				Parts: completedParts,
			},
		},
	)
	if err != nil {
		completion, reconcileErr, reconciled := service.reconcileCompletedUpload(
			ctx,
			uploadState,
			fingerprint,
			expectedSize,
			err,
		)
		if reconciled {
			if reconcileErr != nil {
				return Completion{}, reconcileErr
			}
			return completion, nil
		}
		if isDeterministicCompletionError(err) {
			if discardErr := service.state.DiscardCompletion(
				context.WithoutCancel(ctx),
				uploadID,
				fingerprint,
			); discardErr != nil {
				return Completion{}, fmt.Errorf(
					"complete multipart: %w",
					errors.Join(err, discardErr),
				)
			}
		}
		return Completion{}, fmt.Errorf("complete multipart upload: %w", err)
	}
	if output == nil || output.ETag == nil || *output.ETag == "" {
		return Completion{}, fmt.Errorf("complete multipart upload: provider returned no ETag")
	}
	completion := Completion{
		ObjectID:  objectID,
		ETag:      *output.ETag,
		VersionID: aws.ToString(output.VersionId),
	}
	if err := service.state.MarkCompleted(
		ctx,
		uploadID,
		fingerprint,
		completion,
	); err != nil {
		return Completion{}, fmt.Errorf("persist completion: %w", err)
	}
	return completion, nil
}

// AbortMultipart idempotently requests provider cleanup.
func (service *Service) AbortMultipart(
	ctx context.Context,
	objectID string,
	uploadID string,
) error {
	if err := validateObjectID(objectID); err != nil {
		return err
	}
	if uploadID == "" {
		return fmt.Errorf("abort multipart: upload ID is required")
	}
	if _, err := service.loadUpload(ctx, objectID, uploadID); err != nil {
		return fmt.Errorf("abort multipart: %w", err)
	}
	_, err := service.client.AbortMultipartUpload(
		ctx,
		&s3.AbortMultipartUploadInput{
			Bucket:   aws.String(service.config.Bucket),
			Key:      aws.String(objectID),
			UploadId: aws.String(uploadID),
		},
	)
	if err != nil {
		if isNoSuchUpload(err) {
			return nil
		}
		return fmt.Errorf("abort multipart upload: %w", err)
	}
	return nil
}

func (service *Service) reconcileCompletedUpload(
	ctx context.Context,
	upload UploadState,
	fingerprint string,
	expectedSize uint64,
	completeErr error,
) (Completion, error, bool) {
	if !isNoSuchUpload(completeErr) {
		return Completion{}, nil, false
	}

	head, err := service.client.HeadObject(
		ctx,
		&s3.HeadObjectInput{
			Bucket: aws.String(service.config.Bucket),
			Key:    aws.String(upload.ObjectID),
		},
	)
	if err != nil {
		return Completion{}, fmt.Errorf(
			"reconcile completed multipart: %w",
			err,
		), true
	}
	if head == nil ||
		head.ContentLength == nil ||
		*head.ContentLength < 0 ||
		uint64(*head.ContentLength) != expectedSize {
		return Completion{}, fmt.Errorf(
			"reconcile completed multipart: object size does not match manifest",
		), true
	}
	if head.ETag == nil || *head.ETag == "" {
		return Completion{}, fmt.Errorf(
			"reconcile completed multipart: object has no ETag",
		), true
	}
	if head.Metadata[transferMetadataKey] != upload.ReconciliationID {
		return Completion{}, fmt.Errorf(
			"reconcile completed multipart: object upload identity does not match",
		), true
	}

	completion := Completion{
		ObjectID:  upload.ObjectID,
		ETag:      *head.ETag,
		VersionID: aws.ToString(head.VersionId),
	}
	if err := service.state.MarkCompleted(
		ctx,
		upload.UploadID,
		fingerprint,
		completion,
	); err != nil {
		return Completion{}, fmt.Errorf("persist reconciled completion: %w", err), true
	}
	return completion, nil, true
}

func (service *Service) loadUpload(
	ctx context.Context,
	objectID string,
	uploadID string,
) (UploadState, error) {
	upload, found, err := service.state.LoadUpload(ctx, uploadID)
	if err != nil {
		return UploadState{}, fmt.Errorf("load upload state: %w", err)
	}
	if !found || upload.ObjectID != objectID {
		return UploadState{}, fmt.Errorf("upload state not found")
	}
	if upload.MaximumPartCount == 0 ||
		upload.MaximumPartCount > service.config.MaximumPartCount {
		return UploadState{}, fmt.Errorf("upload state has invalid part limit")
	}
	return upload, nil
}

func comparePartManifests(
	requested []protocol.UploadedPart,
	provider []protocol.UploadedPart,
) error {
	if len(requested) != len(provider) {
		return fmt.Errorf("provider part count differs from request")
	}
	for index := range requested {
		if requested[index] != provider[index] {
			return fmt.Errorf("provider part %d differs from request", index+1)
		}
	}
	return nil
}

func completionFingerprint(
	objectID string,
	uploadID string,
	parts []protocol.UploadedPart,
) (string, uint64) {
	var value strings.Builder
	value.WriteString(objectID)
	value.WriteByte(0)
	value.WriteString(uploadID)
	for _, part := range parts {
		value.WriteString(strconv.FormatUint(uint64(part.PartNumber), 10))
		value.WriteByte(':')
		value.WriteString(strconv.FormatUint(part.Size, 10))
		value.WriteByte(':')
		value.WriteString(strconv.Itoa(len(part.ETag)))
		value.WriteByte(':')
		value.WriteString(part.ETag)
		value.WriteByte(';')
	}
	sum := sha256.Sum256([]byte(value.String()))

	var totalSize uint64
	for _, part := range parts {
		totalSize += part.Size
	}
	return hex.EncodeToString(sum[:]), totalSize
}

func newReconciliationID() (string, error) {
	value := make([]byte, 32)
	if _, err := rand.Read(value); err != nil {
		return "", err
	}
	return hex.EncodeToString(value), nil
}

func (service *Service) convertPresigned(
	presigned *v4.PresignedHTTPRequest,
	expectedMethod protocol.Method,
) (protocol.SignedRequest, error) {
	if presigned == nil {
		return protocol.SignedRequest{}, fmt.Errorf("presign response is nil")
	}
	method, err := parseMethod(presigned.Method)
	if err != nil {
		return protocol.SignedRequest{}, err
	}
	if method != expectedMethod {
		return protocol.SignedRequest{}, fmt.Errorf(
			"presign response method %q does not match requested operation",
			presigned.Method,
		)
	}

	names := make([]string, 0, len(presigned.SignedHeader))
	for name := range presigned.SignedHeader {
		names = append(names, name)
	}
	sort.Strings(names)
	headers := []protocol.Header{}
	for _, name := range names {
		for _, value := range presigned.SignedHeader[name] {
			headers = append(headers, protocol.Header{
				Name:  name,
				Value: value,
			})
		}
	}

	request := protocol.SignedRequest{
		URL:       presigned.URL,
		Method:    method,
		Headers:   headers,
		ExpiresAt: service.config.Now().Add(service.config.Lease),
	}
	if err := protocol.ValidateSignedRequest(
		request,
		service.config.EndpointPolicy,
		service.config.Now(),
	); err != nil {
		return protocol.SignedRequest{}, fmt.Errorf(
			"presign response validation: %w",
			err,
		)
	}
	return request, nil
}

func (service *Service) presignOptions(options *s3.PresignOptions) {
	options.Expires = service.config.Lease
}

func validateClientConfig(config ClientConfig) error {
	if !config.UsePathStyle {
		return fmt.Errorf("new SDK client: custom endpoints require path-style addressing")
	}
	parsed, err := url.Parse(config.Endpoint)
	if err != nil || parsed.Hostname() == "" || parsed.User != nil {
		return fmt.Errorf("new SDK client: endpoint is invalid")
	}
	if parsed.RawQuery != "" || strings.Contains(config.Endpoint, "#") {
		return fmt.Errorf("new SDK client: endpoint must not contain query or fragment")
	}
	switch parsed.Scheme {
	case "https":
	case "http":
		hostname := parsed.Hostname()
		loopbackName := strings.EqualFold(hostname, "localhost")
		loopbackIP := net.ParseIP(hostname).IsLoopback()
		if !config.AllowInsecureLoopback || (!loopbackName && !loopbackIP) {
			return fmt.Errorf(
				"new SDK client: insecure endpoint requires explicit loopback opt-in",
			)
		}
	default:
		return fmt.Errorf("new SDK client: endpoint scheme is unsupported")
	}
	if config.Region == "" {
		return fmt.Errorf("new SDK client: region is required")
	}
	if config.AccessKeyID == "" || config.SecretKey == "" {
		return fmt.Errorf("new SDK client: credentials are required")
	}
	return nil
}

func validateObjectID(objectID string) error {
	if objectID == "" || len(objectID) > 1024 || !utf8.ValidString(objectID) {
		return fmt.Errorf("object ID must be non-empty valid bounded UTF-8")
	}
	return nil
}

func parseMethod(value string) (protocol.Method, error) {
	switch strings.ToUpper(value) {
	case "GET":
		return protocol.MethodGet, nil
	case "PUT":
		return protocol.MethodPut, nil
	default:
		return protocol.MethodUnspecified, fmt.Errorf(
			"presign response has unsupported method %q",
			value,
		)
	}
}

func optionalString(value string) *string {
	if value == "" {
		return nil
	}
	return aws.String(value)
}

func isNoSuchUpload(err error) bool {
	var apiError smithy.APIError
	return errors.As(err, &apiError) && apiError.ErrorCode() == "NoSuchUpload"
}

func isDeterministicCompletionError(err error) bool {
	var apiError smithy.APIError
	if !errors.As(err, &apiError) {
		return false
	}
	switch apiError.ErrorCode() {
	case "EntityTooLarge",
		"EntityTooSmall",
		"InvalidArgument",
		"InvalidPart",
		"InvalidPartOrder",
		"InvalidRequest",
		"MalformedXML":
		return true
	default:
		return false
	}
}

func minUint64(left, right uint64) uint64 {
	if left < right {
		return left
	}
	return right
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
