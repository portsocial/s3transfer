package protocol

import (
	"fmt"
	"net"
	"net/url"
	"strings"
	"time"
	"unicode/utf8"

	"golang.org/x/net/http/httpguts"
)

const (
	defaultMaximumURLBytes       = 16 * 1024
	defaultMaximumIdentifierSize = 200
	maximumS3PartSize            = 5 * 1024 * 1024 * 1024
	maximumS3PartCount           = 10_000
	minimumS3PartSize            = 5 * 1024 * 1024
	maximumEncryptionChunkSize   = 1024 * 1024
	maximumHeaderValueSize       = 8 * 1024
)

var forbiddenSignedHeaders = map[string]struct{}{
	"authorization":        {},
	"connection":           {},
	"cookie":               {},
	"keep-alive":           {},
	"proxy-authorization":  {},
	"proxy-connection":     {},
	"set-cookie":           {},
	"te":                   {},
	"trailer":              {},
	"transfer-encoding":    {},
	"upgrade":              {},
	"x-amz-security-token": {},
}

// ValidationError identifies a rejected field without echoing sensitive input.
type ValidationError struct {
	Field string
	Rule  string
}

// Error returns a stable, input-free validation description.
func (err *ValidationError) Error() string {
	return fmt.Sprintf("invalid %s: %s", err.Field, err.Rule)
}

// ValidateSignedRequest validates opaque authorization without rewriting it.
func ValidateSignedRequest(
	request SignedRequest,
	policy EndpointPolicy,
	now time.Time,
) error {
	if err := validateMethod(request.Method); err != nil {
		return err
	}

	maxURLBytes := policy.MaxURLBytes
	if maxURLBytes == 0 {
		maxURLBytes = defaultMaximumURLBytes
	}
	if len(request.URL) == 0 || len(request.URL) > maxURLBytes {
		return invalid("url", "must be non-empty and within the configured limit")
	}

	parsed, err := url.Parse(request.URL)
	if err != nil || parsed.Opaque != "" {
		return invalid("url", "must be an absolute hierarchical URI")
	}
	if parsed.Hostname() == "" {
		return invalid("url", "host is required")
	}
	if parsed.User != nil {
		return invalid("url", "userinfo is forbidden")
	}
	if strings.Contains(request.URL, "#") {
		return invalid("url", "fragments are forbidden")
	}
	if err := validateScheme(parsed, policy); err != nil {
		return err
	}
	if err := validateHeaders(request.Headers); err != nil {
		return err
	}
	if !request.ExpiresAt.After(now) {
		return invalid("expires_at", "must be in the future")
	}
	return nil
}

// ValidateUploadIntent validates an upload before provider calls.
func ValidateUploadIntent(intent UploadIntent, limits Limits) error {
	maxIdentifierBytes := limits.MaxIdentifierBytes
	if maxIdentifierBytes == 0 {
		maxIdentifierBytes = defaultMaximumIdentifierSize
	}
	if err := validateIdentifier("client_transfer_id", intent.ClientTransferID, maxIdentifierBytes); err != nil {
		return err
	}
	if err := validateIdentifier("object_id", intent.ObjectID, maxIdentifierBytes*4); err != nil {
		return err
	}
	if intent.PlaintextSize != nil &&
		limits.MaxObjectSize > 0 &&
		*intent.PlaintextSize > limits.MaxObjectSize {
		return invalid("plaintext_size", "exceeds the object limit")
	}
	if len(intent.ContentType) > maximumHeaderValueSize ||
		!httpguts.ValidHeaderFieldValue(intent.ContentType) {
		return invalid("content_type", "must be a valid bounded header value")
	}
	if err := validateAlgorithm(intent.Encryption); err != nil {
		return err
	}
	invalidPartSize := intent.PreferredPartSize != 0 &&
		(intent.PreferredPartSize < minimumS3PartSize ||
			intent.PreferredPartSize > maximumS3PartSize)
	if invalidPartSize {
		return invalid("preferred_part_size", "must be within S3 multipart limits")
	}
	maxPartCount := limits.MaxPartCount
	if maxPartCount == 0 || maxPartCount > maximumS3PartCount {
		maxPartCount = maximumS3PartCount
	}
	if intent.MaximumPartCount > maxPartCount {
		return invalid("maximum_part_count", "exceeds the configured limit")
	}
	return nil
}

// ValidateEncryptionAuthorization validates sensitive keying material without
// including it in errors.
func ValidateEncryptionAuthorization(
	authorization EncryptionAuthorization,
	now time.Time,
) error {
	if authorization.Algorithm == AlgorithmNone {
		if len(authorization.Key) != 0 || len(authorization.ContextID) != 0 {
			return invalid("encryption", "unencrypted authorization must not carry key data")
		}
		return nil
	}
	if authorization.Algorithm != AlgorithmAES256GCM {
		return invalid("encryption.algorithm", "is unsupported")
	}
	if len(authorization.Key) != 32 {
		return invalid("encryption.key", "must be 32 bytes")
	}
	if len(authorization.ContextID) != 16 {
		return invalid("encryption.context_id", "must be 16 bytes")
	}
	if authorization.ChunkSize == 0 ||
		authorization.ChunkSize > maximumEncryptionChunkSize {
		return invalid("encryption.chunk_size", "is outside the supported range")
	}
	if !authorization.Expiration.After(now) {
		return invalid("encryption.expiration", "must be in the future")
	}
	return nil
}

// ValidatePartManifest validates an ordered, provider-owned completion manifest.
func ValidatePartManifest(parts []UploadedPart, limits Limits) error {
	if len(parts) == 0 {
		return invalid("parts", "must not be empty")
	}
	limit := limits.MaxPartCount
	if limit == 0 || limit > maximumS3PartCount {
		limit = maximumS3PartCount
	}
	if uint64(len(parts)) > uint64(limit) {
		return invalid("parts", "exceeds the configured part count")
	}

	previous := uint32(0)
	var totalSize uint64
	for index, part := range parts {
		if part.PartNumber == 0 || part.PartNumber > limit {
			return invalid(partField(index, "part_number"), "is outside the supported range")
		}
		if part.PartNumber <= previous {
			return invalid(partField(index, "part_number"), "must be strictly increasing")
		}
		if part.Size == 0 || part.Size > maximumS3PartSize {
			return invalid(partField(index, "size"), "is outside the S3 part range")
		}
		if index < len(parts)-1 && part.Size < minimumS3PartSize {
			return invalid(
				partField(index, "size"),
				"must be at least 5 MiB for non-final parts",
			)
		}
		if totalSize > ^uint64(0)-part.Size {
			return invalid(partField(index, "size"), "overflows the aggregate object size")
		}
		totalSize += part.Size
		if limits.MaxObjectSize > 0 && totalSize > limits.MaxObjectSize {
			return invalid(partField(index, "size"), "exceeds the object limit")
		}
		invalidETag := part.ETag == "" ||
			len(part.ETag) > maximumHeaderValueSize ||
			!httpguts.ValidHeaderFieldValue(part.ETag)
		if invalidETag {
			return invalid(partField(index, "etag"), "is invalid")
		}
		previous = part.PartNumber
	}
	return nil
}

func validateScheme(parsed *url.URL, policy EndpointPolicy) error {
	switch parsed.Scheme {
	case "https":
		return nil
	case "http":
		hostname := parsed.Hostname()
		isLoopbackName := strings.EqualFold(hostname, "localhost")
		isLoopbackIP := net.ParseIP(hostname).IsLoopback()
		if policy.AllowInsecureLoopback && (isLoopbackName || isLoopbackIP) {
			return nil
		}
		return invalid("url.scheme", "http is limited to explicitly enabled loopback tests")
	default:
		return invalid("url.scheme", "must be https")
	}
}

func validateHeaders(headers []Header) error {
	seen := make(map[string]struct{}, len(headers))
	for index, header := range headers {
		name := strings.ToLower(header.Name)
		if !httpguts.ValidHeaderFieldName(header.Name) {
			return invalid(headerField(index, "name"), "must be a valid HTTP token")
		}
		if _, forbidden := forbiddenSignedHeaders[name]; forbidden {
			return invalid(headerField(index, "name"), "is unsafe to forward")
		}
		if len(header.Value) == 0 ||
			len(header.Value) > maximumHeaderValueSize ||
			!httpguts.ValidHeaderFieldValue(header.Value) {
			return invalid(headerField(index, "value"), "must be a valid bounded value")
		}
		if _, duplicate := seen[name]; duplicate {
			return invalid(headerField(index, "name"), "must not be duplicated")
		}
		seen[name] = struct{}{}
	}
	return nil
}

func validateMethod(method Method) error {
	switch method {
	case MethodGet, MethodPut:
		return nil
	default:
		return invalid("method", "must be GET or PUT")
	}
}

func validateAlgorithm(algorithm Algorithm) error {
	switch algorithm {
	case AlgorithmNone, AlgorithmAES256GCM:
		return nil
	default:
		return invalid("encryption_algorithm", "is unsupported")
	}
}

func validateIdentifier(field, value string, maxBytes int) error {
	if value == "" || len(value) > maxBytes || !utf8.ValidString(value) {
		return invalid(field, "must be valid bounded UTF-8")
	}
	return nil
}

func invalid(field, rule string) *ValidationError {
	return &ValidationError{
		Field: field,
		Rule:  rule,
	}
}

func headerField(index int, field string) string {
	return fmt.Sprintf("headers[%d].%s", index, field)
}

func partField(index int, field string) string {
	return fmt.Sprintf("parts[%d].%s", index, field)
}
