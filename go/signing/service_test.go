package signing

import (
	"context"
	"net/http"
	"testing"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	v4 "github.com/aws/aws-sdk-go-v2/aws/signer/v4"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/aws/aws-sdk-go-v2/service/s3/types"
	"github.com/aws/smithy-go"

	"github.com/portsocial/s3transfer/go/protocol"
)

func TestPresignPutUsesOpaqueCapability(t *testing.T) {
	t.Parallel()

	now := time.Date(2026, 12, 2, 18, 0, 0, 0, time.UTC)
	presigner := &fakePresigner{
		putResponse: &v4.PresignedHTTPRequest{
			URL:    "https://storage.example.test/bucket/object?X-Amz-Signature=opaque",
			Method: http.MethodPut,
			SignedHeader: http.Header{
				"x-amz-meta-owner": []string{"application"},
			},
		},
	}
	service := newTestService(t, presigner)
	size := uint64(51200)

	request, err := service.PresignPut(
		context.Background(),
		"bucket/object",
		&size,
		"application/octet-stream",
	)
	if err != nil {
		t.Fatalf("PresignPut(): %v", err)
	}
	if request.URL != presigner.putResponse.URL {
		t.Fatalf("URL = %q, want opaque URL %q", request.URL, presigner.putResponse.URL)
	}
	if request.Method != protocol.MethodPut {
		t.Fatalf("method = %d, want PUT", request.Method)
	}
	if got := len(request.Headers); got != 1 {
		t.Fatalf("header count = %d, want 1", got)
	}
	if request.Headers[0].Name != "x-amz-meta-owner" {
		t.Fatalf("header name = %q", request.Headers[0].Name)
	}
	wantExpiry := now.Add(testLease)
	if !request.ExpiresAt.Equal(wantExpiry) {
		t.Fatalf("expiry = %s, want %s", request.ExpiresAt, wantExpiry)
	}
	if presigner.putInput == nil || aws.ToString(presigner.putInput.Key) != "bucket/object" {
		t.Fatal("presigner did not receive the object key")
	}
	if presigner.putInput.ContentLength == nil ||
		*presigner.putInput.ContentLength != int64(size) {
		t.Fatal("presigner did not receive the exact content length")
	}
	if presigner.putInput.ContentType == nil ||
		*presigner.putInput.ContentType != "application/octet-stream" {
		t.Fatal("presigner did not receive the content type")
	}
}

func TestPresignPartsRejectsUnsafeBatch(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakePresigner{})

	if _, err := service.PresignParts(
		context.Background(),
		"object",
		"upload-id",
		[]uint32{1, 1},
	); err == nil {
		t.Fatal("PresignParts accepted duplicate part numbers")
	}

	parts := make([]uint32, 1001)
	for index := range parts {
		parts[index] = uint32(index + 1)
	}
	if _, err := service.PresignParts(
		context.Background(),
		"object",
		"upload-id",
		parts,
	); err == nil {
		t.Fatal("PresignParts accepted an oversized batch")
	}
}

func TestPresignPutLimitsAndKnownLength(t *testing.T) {
	t.Parallel()

	service := newTestService(t, &fakePresigner{})
	if _, err := service.PresignPut(
		context.Background(),
		"object",
		nil,
		"application/octet-stream",
	); err == nil {
		t.Fatal("PresignPut accepted unknown length")
	}

	tooLarge := uint64(5*1024*1024*1024 + 1)
	if _, err := service.PresignPut(
		context.Background(),
		"object",
		&tooLarge,
		"application/octet-stream",
	); err == nil {
		t.Fatal("PresignPut accepted a single PUT above 5 GiB")
	}
}

func TestPresignPutBindsZeroLengthBody(t *testing.T) {
	t.Parallel()

	presigner := &fakePresigner{
		putResponse: &v4.PresignedHTTPRequest{
			URL:    "https://storage.example.test/object",
			Method: http.MethodPut,
		},
	}
	service := newTestService(t, presigner)
	size := uint64(0)
	if _, err := service.PresignPut(
		context.Background(),
		"object",
		&size,
		"",
	); err != nil {
		t.Fatalf("PresignPut(): %v", err)
	}
	if presigner.putInput == nil ||
		aws.ToString(presigner.putInput.ChecksumSHA256) != emptySHA256Base64 {
		t.Fatal("zero-length PUT did not include the signed empty SHA-256")
	}
}

func TestCreateAndCompleteMultipart(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		createOutput: &s3.CreateMultipartUploadOutput{
			UploadId: aws.String("upload-id"),
		},
		completeOutput: &s3.CompleteMultipartUploadOutput{
			ETag:      aws.String(`"etag"`),
			VersionId: aws.String("version"),
		},
		listOutputs: []*s3.ListPartsOutput{
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(1),
						ETag:       aws.String(`"part-1"`),
						Size:       aws.Int64(16 * 1024 * 1024),
					},
					{
						PartNumber: aws.Int32(2),
						ETag:       aws.String(`"part-2"`),
						Size:       aws.Int64(16 * 1024 * 1024),
					},
				},
			},
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	size := uint64(32 * 1024 * 1024)

	upload, err := service.CreateMultipart(
		context.Background(),
		protocol.UploadIntent{
			ClientTransferID: "transfer-1",
			ObjectID:         "object",
			PlaintextSize:    &size,
			ContentType:      "application/octet-stream",
			Encryption:       protocol.AlgorithmNone,
			MaximumPartCount: 2,
		},
	)
	if err != nil {
		t.Fatalf("CreateMultipart(): %v", err)
	}
	if upload.UploadID != "upload-id" {
		t.Fatalf("upload ID = %q, want upload-id", upload.UploadID)
	}
	if upload.MaximumPartCount != 2 {
		t.Fatalf(
			"maximum part count = %d, want caller limit 2",
			upload.MaximumPartCount,
		)
	}
	if client.createInput == nil ||
		aws.ToString(client.createInput.Bucket) != "test-bucket" ||
		aws.ToString(client.createInput.Key) != "object" {
		t.Fatal("CreateMultipart did not use the configured bucket and object")
	}

	parts := []protocol.UploadedPart{
		{PartNumber: 1, ETag: `"part-1"`, Size: 16 * 1024 * 1024},
		{PartNumber: 2, ETag: `"part-2"`, Size: 16 * 1024 * 1024},
	}
	result, err := service.CompleteMultipart(
		context.Background(),
		"object",
		upload.UploadID,
		parts,
	)
	if err != nil {
		t.Fatalf("CompleteMultipart(): %v", err)
	}
	if result.ETag != `"etag"` || result.VersionID != "version" {
		t.Fatalf("completion result = %+v", result)
	}
	if len(client.completeInput.MultipartUpload.Parts) != len(parts) {
		t.Fatalf(
			"complete part count = %d, want %d",
			len(client.completeInput.MultipartUpload.Parts),
			len(parts),
		)
	}
}

func TestCompleteMultipartIsCachedByManifest(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		completeOutput: &s3.CompleteMultipartUploadOutput{
			ETag: aws.String(`"etag"`),
		},
		listOutputs: []*s3.ListPartsOutput{
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(1),
						ETag:       aws.String(`"part"`),
						Size:       aws.Int64(5 * 1024 * 1024),
					},
				},
			},
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	if err := service.state.SaveUpload(context.Background(), UploadState{
		UploadID:         "upload-id",
		ObjectID:         "object",
		ClientTransferID: "transfer",
		MaximumPartCount: 1000,
	}); err != nil {
		t.Fatalf("SaveUpload(): %v", err)
	}
	parts := []protocol.UploadedPart{
		{PartNumber: 1, ETag: `"part"`, Size: 5 * 1024 * 1024},
	}
	first, err := service.CompleteMultipart(
		context.Background(),
		"object",
		"upload-id",
		parts,
	)
	if err != nil {
		t.Fatalf("CompleteMultipart(first): %v", err)
	}
	second, err := service.CompleteMultipart(
		context.Background(),
		"object",
		"upload-id",
		parts,
	)
	if err != nil {
		t.Fatalf("CompleteMultipart(retry): %v", err)
	}
	if second != first {
		t.Fatalf("retry result = %+v, want %+v", second, first)
	}
	if client.completeCalls != 1 {
		t.Fatalf("provider completion calls = %d, want 1", client.completeCalls)
	}
}

func TestCompleteMultipartRejectsUnobservedClientSize(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		listOutputs: []*s3.ListPartsOutput{
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(1),
						ETag:       aws.String(`"part"`),
						Size:       aws.Int64(6 * 1024 * 1024),
					},
				},
			},
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	if err := service.state.SaveUpload(context.Background(), UploadState{
		UploadID:         "upload-id",
		ObjectID:         "object",
		ClientTransferID: "transfer",
		ReconciliationID: "server-token",
		MaximumPartCount: 1000,
	}); err != nil {
		t.Fatalf("SaveUpload(): %v", err)
	}

	_, err := service.CompleteMultipart(
		context.Background(),
		"object",
		"upload-id",
		[]protocol.UploadedPart{
			{PartNumber: 1, ETag: `"part"`, Size: 5 * 1024 * 1024},
		},
	)
	if err == nil {
		t.Fatal("CompleteMultipart accepted a client size different from S3")
	}
	if client.completeCalls != 0 {
		t.Fatal("provider completion was called for an unverified manifest")
	}
}

func TestCompleteMultipartRecoversAfterProviderRejection(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		completeErr: &smithy.GenericAPIError{
			Code:    "InvalidPart",
			Message: "part changed",
		},
		completeOutput: &s3.CompleteMultipartUploadOutput{
			ETag: aws.String(`"final"`),
		},
		listOutputs: []*s3.ListPartsOutput{
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(1),
						ETag:       aws.String(`"old-part"`),
						Size:       aws.Int64(5 * 1024 * 1024),
					},
				},
			},
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(1),
						ETag:       aws.String(`"new-part"`),
						Size:       aws.Int64(5 * 1024 * 1024),
					},
				},
			},
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	if err := service.state.SaveUpload(context.Background(), UploadState{
		UploadID:         "upload-id",
		ObjectID:         "object",
		ClientTransferID: "transfer",
		ReconciliationID: "server-token",
		MaximumPartCount: 1000,
	}); err != nil {
		t.Fatalf("SaveUpload(): %v", err)
	}

	oldParts := []protocol.UploadedPart{
		{PartNumber: 1, ETag: `"old-part"`, Size: 5 * 1024 * 1024},
	}
	if _, err := service.CompleteMultipart(
		context.Background(),
		"object",
		"upload-id",
		oldParts,
	); err == nil {
		t.Fatal("CompleteMultipart accepted a rejected provider manifest")
	}

	client.completeErr = nil
	newParts := []protocol.UploadedPart{
		{PartNumber: 1, ETag: `"new-part"`, Size: 5 * 1024 * 1024},
	}
	result, err := service.CompleteMultipart(
		context.Background(),
		"object",
		"upload-id",
		newParts,
	)
	if err != nil {
		t.Fatalf("CompleteMultipart(corrected): %v", err)
	}
	if result.ETag != `"final"` {
		t.Fatalf("completion ETag = %q", result.ETag)
	}
}

func TestListPartsPaginates(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		listOutputs: []*s3.ListPartsOutput{
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(1),
						ETag:       aws.String(`"one"`),
						Size:       aws.Int64(5 * 1024 * 1024),
					},
				},
				IsTruncated:          aws.Bool(true),
				NextPartNumberMarker: aws.String("1"),
			},
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(2),
						ETag:       aws.String(`"two"`),
						Size:       aws.Int64(200),
					},
				},
				IsTruncated: aws.Bool(false),
			},
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	if err := service.state.SaveUpload(context.Background(), UploadState{
		UploadID:         "upload-id",
		ObjectID:         "object",
		ClientTransferID: "transfer",
		MaximumPartCount: 1000,
	}); err != nil {
		t.Fatalf("SaveUpload(): %v", err)
	}

	parts, err := service.ListParts(context.Background(), "object", "upload-id")
	if err != nil {
		t.Fatalf("ListParts(): %v", err)
	}
	if len(parts) != 2 {
		t.Fatalf("part count = %d, want 2", len(parts))
	}
	if parts[1].PartNumber != 2 || parts[1].ETag != `"two"` {
		t.Fatalf("second part = %+v", parts[1])
	}
	if len(client.listInputs) != 2 {
		t.Fatalf("list call count = %d, want 2", len(client.listInputs))
	}
}

func TestListPartsRejectsMalformedProviderValues(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		listOutputs: []*s3.ListPartsOutput{
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(-1),
						ETag:       aws.String(`"etag"`),
						Size:       aws.Int64(5 * 1024 * 1024),
					},
				},
			},
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	if err := service.state.SaveUpload(context.Background(), UploadState{
		UploadID:         "upload-id",
		ObjectID:         "object",
		ClientTransferID: "transfer",
		MaximumPartCount: 1000,
	}); err != nil {
		t.Fatalf("SaveUpload(): %v", err)
	}

	if _, err := service.ListParts(
		context.Background(),
		"object",
		"upload-id",
	); err == nil {
		t.Fatal("ListParts accepted a negative provider part number")
	}
}

func TestAbortMultipartIsIdempotent(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		abortErr: &smithy.GenericAPIError{
			Code:    "NoSuchUpload",
			Message: "already absent",
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	if err := service.state.SaveUpload(context.Background(), UploadState{
		UploadID:         "upload-id",
		ObjectID:         "object",
		ClientTransferID: "transfer",
		MaximumPartCount: 1000,
	}); err != nil {
		t.Fatalf("SaveUpload(): %v", err)
	}

	if err := service.AbortMultipart(
		context.Background(),
		"object",
		"upload-id",
	); err != nil {
		t.Fatalf("AbortMultipart(): %v", err)
	}
}

func TestCompleteMultipartReconcilesLostResponse(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		createOutput: &s3.CreateMultipartUploadOutput{
			UploadId: aws.String("upload-id"),
		},
		completeErr: &smithy.GenericAPIError{
			Code:    "NoSuchUpload",
			Message: "already completed",
		},
		listOutputs: []*s3.ListPartsOutput{
			{
				Parts: []types.Part{
					{
						PartNumber: aws.Int32(1),
						ETag:       aws.String(`"part-etag"`),
						Size:       aws.Int64(5 * 1024 * 1024),
					},
				},
			},
		},
		headOutput: &s3.HeadObjectOutput{
			ContentLength: aws.Int64(5 * 1024 * 1024),
			ETag:          aws.String(`"final-etag"`),
			VersionId:     aws.String("version"),
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	upload, err := service.CreateMultipart(
		context.Background(),
		protocol.UploadIntent{
			ClientTransferID: "retry-transfer",
			ObjectID:         "object",
			Encryption:       protocol.AlgorithmNone,
		},
	)
	if err != nil {
		t.Fatalf("CreateMultipart(): %v", err)
	}
	state, found, err := service.state.LoadUpload(
		context.Background(),
		upload.UploadID,
	)
	if err != nil || !found {
		t.Fatalf("LoadUpload(): found=%t, err=%v", found, err)
	}
	client.headOutput.Metadata = map[string]string{
		transferMetadataKey: state.ReconciliationID,
	}

	completion, err := service.CompleteMultipart(
		context.Background(),
		upload.ObjectID,
		upload.UploadID,
		[]protocol.UploadedPart{
			{PartNumber: 1, ETag: `"part-etag"`, Size: 5 * 1024 * 1024},
		},
	)
	if err != nil {
		t.Fatalf("CompleteMultipart(): %v", err)
	}
	if completion.ETag != `"final-etag"` {
		t.Fatalf("completion ETag = %q", completion.ETag)
	}
	if client.headInput == nil {
		t.Fatal("CompleteMultipart did not reconcile the committed object")
	}
}

func TestCompleteMultipartRejectsStaleObjectReconciliation(t *testing.T) {
	t.Parallel()

	client := &fakeS3Client{
		completeErr: &smithy.GenericAPIError{
			Code:    "NoSuchUpload",
			Message: "already absent",
		},
		headOutput: &s3.HeadObjectOutput{
			ContentLength: aws.Int64(5 * 1024 * 1024),
			ETag:          aws.String(`"etag"`),
			Metadata: map[string]string{
				transferMetadataKey: "old-token",
			},
		},
	}
	service := newTestService(t, &fakePresigner{})
	service.client = client
	state := UploadState{
		UploadID:         "upload-id",
		ObjectID:         "object",
		ClientTransferID: "reused-client-id",
		ReconciliationID: "new-server-token",
		MaximumPartCount: 1000,
	}
	if err := service.state.SaveUpload(context.Background(), state); err != nil {
		t.Fatalf("SaveUpload(): %v", err)
	}
	parts := []protocol.UploadedPart{
		{PartNumber: 1, ETag: `"part"`, Size: 5 * 1024 * 1024},
	}
	client.listOutputs = []*s3.ListPartsOutput{
		{
			Parts: []types.Part{
				{
					PartNumber: aws.Int32(1),
					ETag:       aws.String(`"part"`),
					Size:       aws.Int64(5 * 1024 * 1024),
				},
			},
		},
	}

	if _, err := service.CompleteMultipart(
		context.Background(),
		state.ObjectID,
		state.UploadID,
		parts,
	); err == nil {
		t.Fatal("CompleteMultipart reconciled an older same-size object")
	}
}

func TestNewSDKClientRejectsRemoteHTTP(t *testing.T) {
	t.Parallel()

	_, _, err := NewSDKClient(ClientConfig{
		Endpoint:     "http://storage.example.test",
		Region:       "us-east-1",
		AccessKeyID:  "test-access",
		SecretKey:    "test-secret",
		UsePathStyle: true,
	})
	if err == nil {
		t.Fatal("NewSDKClient accepted a remote HTTP endpoint")
	}
}

func TestNewSDKClientAllowsExplicitLoopbackHTTP(t *testing.T) {
	t.Parallel()

	client, presigner, err := NewSDKClient(ClientConfig{
		Endpoint:              "http://127.0.0.1:4566",
		Region:                "us-east-1",
		AccessKeyID:           "test-access",
		SecretKey:             "test-secret",
		UsePathStyle:          true,
		AllowInsecureLoopback: true,
	})
	if err != nil {
		t.Fatalf("NewSDKClient(): %v", err)
	}
	if client == nil || presigner == nil {
		t.Fatal("NewSDKClient returned nil dependency")
	}
}

func TestNewSDKClientRequiresPathStyleForCustomEndpoint(t *testing.T) {
	t.Parallel()

	_, _, err := NewSDKClient(ClientConfig{
		Endpoint:    "https://storage.example.test",
		Region:      "us-east-1",
		AccessKeyID: "test-access",
		SecretKey:   "test-secret",
	})
	if err == nil {
		t.Fatal("NewSDKClient accepted virtual-host addressing for a custom endpoint")
	}
}

func TestNewServiceRejectsMissingObjectLimit(t *testing.T) {
	t.Parallel()

	_, err := NewService(
		&fakeS3Client{},
		&fakePresigner{},
		Config{
			Bucket:           "bucket",
			Lease:            time.Minute,
			PartSize:         5 * 1024 * 1024,
			MaximumPartCount: 1000,
		},
	)
	if err == nil {
		t.Fatal("NewService accepted a missing maximum object size")
	}
}

func TestNewServiceRequiresStateStore(t *testing.T) {
	t.Parallel()

	_, err := NewService(
		&fakeS3Client{},
		&fakePresigner{},
		Config{
			Bucket:            "bucket",
			Lease:             time.Minute,
			PartSize:          5 * 1024 * 1024,
			MaximumPartCount:  1000,
			MaximumObjectSize: 1 << 40,
		},
	)
	if err == nil {
		t.Fatal("NewService silently accepted process-local state")
	}
}

func TestNewServiceRejectsTypedNilDependency(t *testing.T) {
	t.Parallel()

	var client *fakeS3Client
	_, err := NewService(
		client,
		&fakePresigner{},
		Config{
			Bucket:            "bucket",
			Lease:             time.Minute,
			PartSize:          5 * 1024 * 1024,
			MaximumPartCount:  1000,
			StateStore:        NewMemoryTransferStateStore(),
			MaximumObjectSize: 1 << 40,
		},
	)
	if err == nil {
		t.Fatal("NewService accepted a typed-nil S3 client")
	}
}

func newTestService(t *testing.T, presigner Presigner) *Service {
	t.Helper()

	service, err := NewService(
		&fakeS3Client{},
		presigner,
		Config{
			Bucket:            "test-bucket",
			Lease:             testLease,
			PartSize:          16 * 1024 * 1024,
			MaximumPartCount:  1000,
			MaximumObjectSize: 1 << 40,
			StateStore:        NewMemoryTransferStateStore(),
			EndpointPolicy:    protocol.EndpointPolicy{},
			Now:               func() time.Time { return testNow },
		},
	)
	if err != nil {
		t.Fatalf("NewService(): %v", err)
	}
	return service
}

const testLease = 5 * time.Minute

var testNow = time.Date(2026, 12, 2, 18, 0, 0, 0, time.UTC)

type fakePresigner struct {
	putInput    *s3.PutObjectInput
	putResponse *v4.PresignedHTTPRequest
	partInput   *s3.UploadPartInput
}

func (fake *fakePresigner) PresignPutObject(
	_ context.Context,
	input *s3.PutObjectInput,
	_ ...func(*s3.PresignOptions),
) (*v4.PresignedHTTPRequest, error) {
	fake.putInput = input
	return fake.putResponse, nil
}

func (fake *fakePresigner) PresignGetObject(
	_ context.Context,
	_ *s3.GetObjectInput,
	_ ...func(*s3.PresignOptions),
) (*v4.PresignedHTTPRequest, error) {
	return &v4.PresignedHTTPRequest{
		URL:    "https://storage.example.test/object",
		Method: http.MethodGet,
	}, nil
}

func (fake *fakePresigner) PresignUploadPart(
	_ context.Context,
	input *s3.UploadPartInput,
	_ ...func(*s3.PresignOptions),
) (*v4.PresignedHTTPRequest, error) {
	fake.partInput = input
	return &v4.PresignedHTTPRequest{
		URL:    "https://storage.example.test/object?partNumber=1&uploadId=opaque",
		Method: http.MethodPut,
	}, nil
}

type fakeS3Client struct {
	createInput    *s3.CreateMultipartUploadInput
	createOutput   *s3.CreateMultipartUploadOutput
	listInputs     []*s3.ListPartsInput
	listOutputs    []*s3.ListPartsOutput
	completeInput  *s3.CompleteMultipartUploadInput
	completeOutput *s3.CompleteMultipartUploadOutput
	completeErr    error
	completeCalls  int
	abortInput     *s3.AbortMultipartUploadInput
	abortErr       error
	headInput      *s3.HeadObjectInput
	headOutput     *s3.HeadObjectOutput
}

func (fake *fakeS3Client) CreateMultipartUpload(
	_ context.Context,
	input *s3.CreateMultipartUploadInput,
	_ ...func(*s3.Options),
) (*s3.CreateMultipartUploadOutput, error) {
	fake.createInput = input
	return fake.createOutput, nil
}

func (fake *fakeS3Client) ListParts(
	_ context.Context,
	input *s3.ListPartsInput,
	_ ...func(*s3.Options),
) (*s3.ListPartsOutput, error) {
	fake.listInputs = append(fake.listInputs, input)
	index := len(fake.listInputs) - 1
	return fake.listOutputs[index], nil
}

func (fake *fakeS3Client) CompleteMultipartUpload(
	_ context.Context,
	input *s3.CompleteMultipartUploadInput,
	_ ...func(*s3.Options),
) (*s3.CompleteMultipartUploadOutput, error) {
	fake.completeInput = input
	fake.completeCalls++
	return fake.completeOutput, fake.completeErr
}

func (fake *fakeS3Client) AbortMultipartUpload(
	_ context.Context,
	input *s3.AbortMultipartUploadInput,
	_ ...func(*s3.Options),
) (*s3.AbortMultipartUploadOutput, error) {
	fake.abortInput = input
	return &s3.AbortMultipartUploadOutput{}, fake.abortErr
}

func (fake *fakeS3Client) HeadObject(
	_ context.Context,
	input *s3.HeadObjectInput,
	_ ...func(*s3.Options),
) (*s3.HeadObjectOutput, error) {
	fake.headInput = input
	return fake.headOutput, nil
}
