package signing

import (
	"context"
	"fmt"
	"sync"
)

// UploadState is durable server-owned state for one multipart upload.
type UploadState struct {
	UploadID         string
	ObjectID         string
	ClientTransferID string
	ReconciliationID string
	MaximumPartCount uint32
}

// CompletionClaim is the atomically claimed result of a completion intent.
type CompletionClaim struct {
	Fingerprint       string
	ProviderValidated bool
	Completed         bool
	Completion        Completion
}

// TransferStateStore persists multipart ownership, caller limits, and
// completion idempotency.
//
// All replicas must share a durable, transactional store. Completion claims
// must be atomic across replicas so retries use the same manifest and can
// recover the recorded completion result.
type TransferStateStore interface {
	SaveUpload(context.Context, UploadState) error
	LoadUpload(context.Context, string) (UploadState, bool, error)
	LoadCompletion(context.Context, string) (CompletionClaim, bool, error)
	ClaimCompletion(context.Context, string, string) (CompletionClaim, error)
	MarkProviderValidated(context.Context, string, string) error
	MarkCompleted(context.Context, string, string, Completion) error
	DiscardCompletion(context.Context, string, string) error
}

// LoadCompletion retrieves a completion claim without creating one.
func (store *MemoryTransferStateStore) LoadCompletion(
	ctx context.Context,
	uploadID string,
) (CompletionClaim, bool, error) {
	if err := ctx.Err(); err != nil {
		return CompletionClaim{}, false, err
	}
	store.mu.Lock()
	claim, found := store.completions[uploadID]
	store.mu.Unlock()
	return claim, found, nil
}

// MemoryTransferStateStore is a concurrency-safe reference implementation.
// Multipart state and completion results are local to one process and lost on
// restart. Use a shared, durable [TransferStateStore] for production deployments.
type MemoryTransferStateStore struct {
	mu          sync.Mutex
	uploads     map[string]UploadState
	completions map[string]CompletionClaim
}

// NewMemoryTransferStateStore creates an empty in-process state store.
// See [MemoryTransferStateStore] for its deployment limits.
func NewMemoryTransferStateStore() *MemoryTransferStateStore {
	return &MemoryTransferStateStore{
		uploads:     map[string]UploadState{},
		completions: map[string]CompletionClaim{},
	}
}

// SaveUpload atomically records upload ownership and limits.
func (store *MemoryTransferStateStore) SaveUpload(
	ctx context.Context,
	state UploadState,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	store.mu.Lock()
	defer store.mu.Unlock()
	previous, exists := store.uploads[state.UploadID]
	if exists && previous != state {
		return fmt.Errorf("upload state conflict for %q", state.UploadID)
	}
	store.uploads[state.UploadID] = state
	return nil
}

// LoadUpload retrieves durable upload ownership and limits.
func (store *MemoryTransferStateStore) LoadUpload(
	ctx context.Context,
	uploadID string,
) (UploadState, bool, error) {
	if err := ctx.Err(); err != nil {
		return UploadState{}, false, err
	}
	store.mu.Lock()
	state, found := store.uploads[uploadID]
	store.mu.Unlock()
	return state, found, nil
}

// ClaimCompletion atomically claims an upload/manifest pair for idempotency.
func (store *MemoryTransferStateStore) ClaimCompletion(
	ctx context.Context,
	uploadID string,
	fingerprint string,
) (CompletionClaim, error) {
	if err := ctx.Err(); err != nil {
		return CompletionClaim{}, err
	}
	store.mu.Lock()
	defer store.mu.Unlock()
	claim, found := store.completions[uploadID]
	if found {
		if claim.Fingerprint != fingerprint {
			return CompletionClaim{}, fmt.Errorf(
				"completion idempotency conflict for %q",
				uploadID,
			)
		}
		return claim, nil
	}
	claim = CompletionClaim{Fingerprint: fingerprint}
	store.completions[uploadID] = claim
	return claim, nil
}

// MarkProviderValidated records that S3-reported parts exactly matched the
// requested completion manifest.
func (store *MemoryTransferStateStore) MarkProviderValidated(
	ctx context.Context,
	uploadID string,
	fingerprint string,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	store.mu.Lock()
	defer store.mu.Unlock()
	claim, found := store.completions[uploadID]
	if !found || claim.Fingerprint != fingerprint {
		return fmt.Errorf("completion claim not found for %q", uploadID)
	}
	claim.ProviderValidated = true
	store.completions[uploadID] = claim
	return nil
}

// MarkCompleted records the provider result for subsequent retries.
func (store *MemoryTransferStateStore) MarkCompleted(
	ctx context.Context,
	uploadID string,
	fingerprint string,
	completion Completion,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	store.mu.Lock()
	defer store.mu.Unlock()
	claim, found := store.completions[uploadID]
	if !found || claim.Fingerprint != fingerprint {
		return fmt.Errorf("completion claim not found for %q", uploadID)
	}
	if !claim.ProviderValidated {
		return fmt.Errorf("completion provider manifest was not validated for %q", uploadID)
	}
	claim.Completed = true
	claim.Completion = completion
	store.completions[uploadID] = claim
	return nil
}

// DiscardCompletion removes an incomplete failed claim while preserving
// completed idempotency results.
func (store *MemoryTransferStateStore) DiscardCompletion(
	ctx context.Context,
	uploadID string,
	fingerprint string,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	store.mu.Lock()
	defer store.mu.Unlock()
	claim, found := store.completions[uploadID]
	if !found {
		return nil
	}
	if claim.Fingerprint != fingerprint {
		return fmt.Errorf("completion claim conflict for %q", uploadID)
	}
	if claim.Completed {
		return fmt.Errorf("completed transfer %q cannot be discarded", uploadID)
	}
	delete(store.completions, uploadID)
	return nil
}
