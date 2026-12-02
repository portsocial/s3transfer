package protocol

import "time"

// Method identifies an S3-presigned HTTP operation.
type Method uint8

const (
	// MethodUnspecified is not a valid operation.
	MethodUnspecified Method = iota
	// MethodGet performs a direct object-storage download.
	MethodGet
	// MethodPut performs a direct object-storage upload.
	MethodPut
)

// Algorithm identifies the client-side encryption envelope.
type Algorithm uint8

const (
	// AlgorithmUnspecified is not a valid authorization choice.
	AlgorithmUnspecified Algorithm = iota
	// AlgorithmNone stores object bytes without client-side encryption.
	AlgorithmNone
	// AlgorithmAES256GCM uses S3 Transfer Encryption Format V1.
	AlgorithmAES256GCM
)

// Header is an exact HTTP header required by a presigned capability.
type Header struct {
	Name  string
	Value string
}

// SignedRequest is opaque backend authorization for one direct HTTP request.
type SignedRequest struct {
	URL       string
	Method    Method
	Headers   []Header
	ExpiresAt time.Time
}

// UploadIntent is a transport-independent upload authorization request.
type UploadIntent struct {
	ClientTransferID  string
	ObjectID          string
	PlaintextSize     *uint64
	ContentType       string
	Encryption        Algorithm
	PreferredPartSize uint64
	MaximumPartCount  uint32
}

// EncryptionAuthorization contains the short-lived object key and framing
// context. It is sensitive backend output and must never be logged.
type EncryptionAuthorization struct {
	Algorithm  Algorithm
	Key        []byte
	ContextID  []byte
	ChunkSize  uint32
	Expiration time.Time
}

// UploadedPart is the provider identity of a committed multipart part.
type UploadedPart struct {
	PartNumber uint32
	ETag       string
	Size       uint64
}

// EndpointPolicy controls which opaque presigned endpoints are accepted.
type EndpointPolicy struct {
	AllowInsecureLoopback bool
	MaxURLBytes           int
}

// Limits are enforced before provider signing or multipart creation.
type Limits struct {
	MaxObjectSize      uint64
	MaxPartCount       uint32
	MaxIdentifierBytes int
}
