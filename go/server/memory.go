package server

import (
	"context"
	"fmt"
	"sync"

	"google.golang.org/protobuf/proto"

	transferpb "github.com/portsocial/s3transfer/go/gen/s3transfer/v1"
)

// MemoryTransferStore is a concurrency-safe reference/test transfer store.
// Its records and idempotency state are local to one process and lost on restart.
// Use a shared, durable [TransferStore] when running multiple replicas.
type MemoryTransferStore struct {
	mu       sync.Mutex
	byID     map[string]TransferRecord
	byClient map[string]string
}

// NewMemoryTransferStore creates an empty in-process reference store.
// See [MemoryTransferStore] for its deployment limits.
func NewMemoryTransferStore() *MemoryTransferStore {
	return &MemoryTransferStore{
		byID:     map[string]TransferRecord{},
		byClient: map[string]string{},
	}
}

// Save atomically records server ownership and client idempotency.
func (store *MemoryTransferStore) Save(
	ctx context.Context,
	record TransferRecord,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	store.mu.Lock()
	defer store.mu.Unlock()
	transferID, found := store.byClient[record.ClientTransferID]
	if found && transferID != record.ID {
		return fmt.Errorf("%w: client transfer ID", ErrConflict)
	}
	previous, found := store.byID[record.ID]
	if found && previous.ObjectID != record.ObjectID {
		return fmt.Errorf("%w: transfer ID", ErrConflict)
	}
	if record.State == 0 {
		record.State = TransferStatePending
	}
	store.byID[record.ID] = cloneRecord(record)
	store.byClient[record.ClientTransferID] = record.ID
	return nil
}

// Load retrieves a server-owned transfer ID.
func (store *MemoryTransferStore) Load(
	ctx context.Context,
	transferID string,
) (TransferRecord, bool, error) {
	if err := ctx.Err(); err != nil {
		return TransferRecord{}, false, err
	}
	store.mu.Lock()
	record, found := store.byID[transferID]
	store.mu.Unlock()
	return cloneRecord(record), found, nil
}

// Transition atomically changes a transfer lifecycle state.
func (store *MemoryTransferStore) Transition(
	ctx context.Context,
	transferID string,
	expected TransferState,
	next TransferState,
	versionID string,
) (TransferRecord, error) {
	if err := ctx.Err(); err != nil {
		return TransferRecord{}, err
	}
	store.mu.Lock()
	defer store.mu.Unlock()
	record, found := store.byID[transferID]
	if !found {
		return TransferRecord{}, ErrNotFound
	}
	if record.State != expected {
		return record, fmt.Errorf("%w: transfer state is %d", ErrConflict, record.State)
	}
	record.State = next
	record.Completed = next == TransferStateCompleted
	if versionID != "" || next == TransferStateCompleted {
		record.VersionID = versionID
	}
	store.byID[transferID] = record
	return cloneRecord(record), nil
}

// LoadClientTransfer retrieves a client idempotency result.
func (store *MemoryTransferStore) LoadClientTransfer(
	ctx context.Context,
	clientTransferID string,
) (TransferRecord, bool, error) {
	if err := ctx.Err(); err != nil {
		return TransferRecord{}, false, err
	}
	store.mu.Lock()
	transferID, found := store.byClient[clientTransferID]
	record := store.byID[transferID]
	store.mu.Unlock()
	return cloneRecord(record), found, nil
}

func cloneRecord(record TransferRecord) TransferRecord {
	if record.Response != nil {
		record.Response = proto.Clone(record.Response).(*transferpb.InitializeTransferResponse)
	}
	if record.PlaintextSize != nil {
		value := *record.PlaintextSize
		record.PlaintextSize = &value
	}
	if record.TransportSize != nil {
		value := *record.TransportSize
		record.TransportSize = &value
	}
	return record
}

// MemoryEncryptionKeyStore is an in-process reference key store.
// Other replicas cannot read its keys, and restarting the process loses them.
// Use a shared, durable [EncryptionKeyStore] to keep encrypted uploads readable.
type MemoryEncryptionKeyStore struct {
	mu         sync.Mutex
	keys       map[string]EncryptionKey
	keyObjects map[string]string
	activeKeys map[string]string
	latestKeys map[string]string
}

// NewMemoryEncryptionKeyStore creates an empty reference key store.
// See [MemoryEncryptionKeyStore] for its deployment limits.
func NewMemoryEncryptionKeyStore() *MemoryEncryptionKeyStore {
	return &MemoryEncryptionKeyStore{
		keys:       map[string]EncryptionKey{},
		keyObjects: map[string]string{},
		activeKeys: map[string]string{},
		latestKeys: map[string]string{},
	}
}

// Save stores sensitive key data in memory only.
func (store *MemoryEncryptionKeyStore) Save(
	ctx context.Context,
	transferID string,
	objectID string,
	key EncryptionKey,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	store.mu.Lock()
	store.keys[transferID] = cloneEncryptionKey(key)
	store.keyObjects[transferID] = objectID
	store.mu.Unlock()
	return nil
}

// Activate makes a transfer key visible only after the object is committed.
func (store *MemoryEncryptionKeyStore) Activate(
	ctx context.Context,
	transferID string,
	versionID string,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	store.mu.Lock()
	defer store.mu.Unlock()
	objectID, found := store.keyObjects[transferID]
	if !found {
		return fmt.Errorf("%w: encryption transfer", ErrNotFound)
	}
	lookup := objectVersionKey(objectID, versionID)
	store.activeKeys[lookup] = transferID
	store.latestKeys[objectID] = transferID
	return nil
}

// LoadTransfer retrieves key data for one transfer.
func (store *MemoryEncryptionKeyStore) LoadTransfer(
	ctx context.Context,
	transferID string,
) (EncryptionKey, bool, error) {
	if err := ctx.Err(); err != nil {
		return EncryptionKey{}, false, err
	}
	store.mu.Lock()
	key, found := store.keys[transferID]
	store.mu.Unlock()
	return cloneEncryptionKey(key), found, nil
}

// LoadObject retrieves the latest non-aborted key for an object.
func (store *MemoryEncryptionKeyStore) LoadObject(
	ctx context.Context,
	objectID string,
	versionID string,
) (EncryptionKey, bool, error) {
	if err := ctx.Err(); err != nil {
		return EncryptionKey{}, false, err
	}
	store.mu.Lock()
	transferID, found := store.activeKeys[objectVersionKey(objectID, versionID)]
	if versionID == "" {
		transferID, found = store.latestKeys[objectID]
	}
	key, keyFound := store.keys[transferID]
	store.mu.Unlock()
	return cloneEncryptionKey(key), found && keyFound, nil
}

// Delete releases one transfer's key and updates the object fallback.
func (store *MemoryEncryptionKeyStore) Delete(
	ctx context.Context,
	transferID string,
) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	store.mu.Lock()
	objectID := store.keyObjects[transferID]
	delete(store.keys, transferID)
	delete(store.keyObjects, transferID)
	for lookup, activeTransferID := range store.activeKeys {
		if activeTransferID == transferID {
			delete(store.activeKeys, lookup)
		}
	}
	if store.latestKeys[objectID] == transferID {
		delete(store.latestKeys, objectID)
	}
	store.mu.Unlock()
	return nil
}

func cloneEncryptionKey(key EncryptionKey) EncryptionKey {
	key.Key = append([]byte{}, key.Key...)
	key.ContextID = append([]byte{}, key.ContextID...)
	return key
}

func objectVersionKey(objectID, versionID string) string {
	return objectID + "\x00" + versionID
}
