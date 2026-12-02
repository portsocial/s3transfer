package server

import (
	"bytes"
	"context"
	"testing"

	transferpb "github.com/portsocial/s3transfer/go/gen/s3transfer/v1"
)

func TestMemoryEncryptionKeyStoreActivatesCommittedVersions(t *testing.T) {
	t.Parallel()

	store := NewMemoryEncryptionKeyStore()
	ctx := context.Background()
	first := EncryptionKey{
		Algorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
		Key:       bytes.Repeat([]byte{1}, 32),
		ContextID: bytes.Repeat([]byte{2}, 16),
	}
	second := EncryptionKey{
		Algorithm: transferpb.EncryptionAlgorithm_ENCRYPTION_ALGORITHM_AES_256_GCM,
		Key:       bytes.Repeat([]byte{3}, 32),
		ContextID: bytes.Repeat([]byte{4}, 16),
	}
	if err := store.Save(ctx, "transfer-1", "object", first); err != nil {
		t.Fatalf("Save(first): %v", err)
	}
	if _, found, err := store.LoadObject(ctx, "object", ""); err != nil {
		t.Fatalf("LoadObject(pending): %v", err)
	} else if found {
		t.Fatal("pending key was visible for download")
	}
	if err := store.Activate(ctx, "transfer-1", "version-1"); err != nil {
		t.Fatalf("Activate(first): %v", err)
	}
	if err := store.Save(ctx, "transfer-2", "object", second); err != nil {
		t.Fatalf("Save(second): %v", err)
	}
	loaded, found, err := store.LoadObject(ctx, "object", "version-1")
	if err != nil {
		t.Fatalf("LoadObject(version-1): %v", err)
	}
	if !found || !bytes.Equal(loaded.Key, first.Key) {
		t.Fatal("versioned object did not retain its committed key")
	}
	loaded, found, err = store.LoadObject(ctx, "object", "")
	if err != nil {
		t.Fatalf("LoadObject(latest): %v", err)
	}
	if !found || !bytes.Equal(loaded.Key, first.Key) {
		t.Fatal("pending replacement shadowed the committed latest key")
	}
	if err := store.Activate(ctx, "transfer-2", "version-2"); err != nil {
		t.Fatalf("Activate(second): %v", err)
	}
	loaded, found, err = store.LoadObject(ctx, "object", "")
	if err != nil {
		t.Fatalf("LoadObject(latest second): %v", err)
	}
	if !found || !bytes.Equal(loaded.Key, second.Key) {
		t.Fatal("completed replacement did not become latest")
	}
}
