package signing

import (
	"context"
	"testing"
)

func TestMemoryTransferStateStoreClaimsOneManifest(t *testing.T) {
	t.Parallel()

	store := NewMemoryTransferStateStore()
	ctx := context.Background()
	state := UploadState{
		UploadID:         "upload",
		ObjectID:         "object",
		ClientTransferID: "transfer",
		MaximumPartCount: 100,
	}

	if err := store.SaveUpload(ctx, state); err != nil {
		t.Fatalf("SaveUpload(): %v", err)
	}
	loaded, found, err := store.LoadUpload(ctx, state.UploadID)
	if err != nil {
		t.Fatalf("LoadUpload(): %v", err)
	}
	if !found || loaded != state {
		t.Fatalf("loaded state = %+v, found = %t", loaded, found)
	}

	claim, err := store.ClaimCompletion(ctx, state.UploadID, "manifest-a")
	if err != nil {
		t.Fatalf("ClaimCompletion(): %v", err)
	}
	if claim.Completed {
		t.Fatal("new claim was already completed")
	}
	if _, err := store.ClaimCompletion(
		ctx,
		state.UploadID,
		"manifest-b",
	); err == nil {
		t.Fatal("ClaimCompletion accepted a different manifest")
	}
	if err := store.MarkProviderValidated(
		ctx,
		state.UploadID,
		"manifest-a",
	); err != nil {
		t.Fatalf("MarkProviderValidated(): %v", err)
	}

	completion := Completion{ObjectID: state.ObjectID, ETag: `"etag"`}
	if err := store.MarkCompleted(
		ctx,
		state.UploadID,
		"manifest-a",
		completion,
	); err != nil {
		t.Fatalf("MarkCompleted(): %v", err)
	}
	claim, err = store.ClaimCompletion(ctx, state.UploadID, "manifest-a")
	if err != nil {
		t.Fatalf("ClaimCompletion(retry): %v", err)
	}
	if !claim.ProviderValidated || !claim.Completed || claim.Completion != completion {
		t.Fatalf("retry claim = %+v", claim)
	}
}

func TestMemoryTransferStateStoreDiscardsFailedClaim(t *testing.T) {
	t.Parallel()

	store := NewMemoryTransferStateStore()
	ctx := context.Background()
	claim, err := store.ClaimCompletion(ctx, "upload", "bad-manifest")
	if err != nil {
		t.Fatalf("ClaimCompletion(): %v", err)
	}
	if claim.Completed {
		t.Fatal("new claim was completed")
	}
	if err := store.MarkProviderValidated(
		ctx,
		"upload",
		"bad-manifest",
	); err != nil {
		t.Fatalf("MarkProviderValidated(): %v", err)
	}
	if err := store.DiscardCompletion(
		ctx,
		"upload",
		"bad-manifest",
	); err != nil {
		t.Fatalf("DiscardCompletion(): %v", err)
	}
	claim, err = store.ClaimCompletion(ctx, "upload", "corrected-manifest")
	if err != nil {
		t.Fatalf("ClaimCompletion(corrected): %v", err)
	}
	if claim.Fingerprint != "corrected-manifest" {
		t.Fatalf("fingerprint = %q", claim.Fingerprint)
	}
}
