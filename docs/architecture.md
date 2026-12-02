# Architecture

## System boundary

S3 Transfer Kit transfers object bytes directly between a client and object
storage. The application backend authorizes those operations and coordinates
multipart state; it never receives file contents.

```text
Dart / Flutter application
  -> AuthorizationProvider -> application backend
  -> HTTP transport --------> S3-compatible object storage

Go reference server
  -> TransferService (transport-independent authorization/signing)
  -> AWS SDK for Go v2 -> S3-compatible object storage
```

The client must never need S3 credentials or implement Signature Version 4.
Presigned URLs and required signed headers are opaque bearer capabilities.

## Package responsibilities

### `s3_transfer`

The pure Dart package owns:

- public models and transfer handles;
- data-source and destination contracts;
- transfer state, progress, event, and error types;
- authorization-provider contracts;
- bounded scheduler and resource permits;
- native and browser HTTP transport interfaces;
- presigned single PUT/GET orchestration;
- multipart upload planning and lifecycle coordination;
- in-session pause/resume and cancellation;
- AES-256-GCM envelope encryption and decryption;
- native gRPC and browser gRPC-Web authorization adapters; and
- standalone encryption utilities.

It has no Flutter dependency and no state-management dependency.

### `s3_transfer_flutter`

The Flutter package adapts:

- Flutter/mobile file handles into core sources and destinations;
- Android WorkManager/foreground-transfer primitives into core handles;
- iOS background `URLSession` sessions into core handles; and
- application lifecycle events into transfer scheduling policy.

Platform-owned upload/download state is translated into the public core event
model. No package-specific application state manager is required.

### Go modules

The Go tree separates:

- `protocol`: transport-independent authorization types and validation;
- `signing`: S3 presigner and multipart coordination;
- `encryption`: the reference binary-envelope implementation;
- `server`: gRPC and gRPC-Web handlers/adapters; and
- `integration`: disposable S3-compatible provider tests.

Third-party Go applications may use `protocol`, `signing`, and `encryption`
without importing or running the reference server command.

## Module boundaries

```text
Public API -> Orchestration -> transport / source / authorization abstractions
                                      |          |               |
                                      v          v               v
                               native/browser  file/blob    app/backend

Reference gRPC adapter -> generated protobuf -> application backend
Go gRPC server ---------> signing/encryption protocol modules
```

Implementations depend on abstractions. The core package must not import
generated protobuf messages, AWS APIs, Flutter, Android/iOS APIs, or a concrete
gRPC implementation in its public models.

## Transfer state machine

The terminal states are `completed`, `cancelled`, and `failed`.

```text
queued -> preparing -> authorizing -> transferring -> finalizing -> completed
   |          |            |                |              |
   +--------->+------------+----------------+--------------> cancelling
                                                         -> cancelled

transferring -> pausing -> paused -> transferring
             -> retrying -> transferring
authorizing/preparing/transferring/finalizing -> failed
```

Pause is best-effort between independently schedulable chunks/parts. Active
requests are allowed to complete or are cancelled according to the operation's
safety policy, and no new work is scheduled while pausing or paused.

Cancellation is idempotent. It stops new scheduling, cancels active requests
where supported, aborts remotely-created multipart state when configured, and
always releases permits and closes sources/destinations.

## Resource model

The global scheduler owns:

- a transfer permit budget;
- a request permit budget;
- a per-transfer part/request limit; and
- a library-managed byte budget.

The byte budget accounts for plaintext chunks, ciphertext chunks, retry
retention, transport preparation, and download buffering under library control.
The runtime, operating system, browser, HTTP implementation, and object-storage
client may use additional memory outside that budget.

A source is opened lazily only after the transfer is scheduled. Chunks and
resources are released in `finally`/cleanup paths on success, failure,
cancellation, pause, and process-level disposal.

## Retry model

Retry is based on operation idempotency:

| Operation | Default retry |
| --- | --- |
| Open/read a replayable source range | Yes |
| Presigned GET | Yes, after a recoverable status/transport failure |
| Presigned single PUT | Only for a known-replayable source |
| Upload part | Yes; overwrite the same part and verify/list before ambiguity resolution |
| Initialize multipart | Use a stable idempotency key or require backend deduplication |
| Complete multipart | Retry with the same upload ID and ordered ETags through the backend |
| Abort multipart | Idempotent retry |
| gRPC unary call | Status/deadline/operation-specific; not indiscriminate |

HTTP `408`, `429`, and applicable `5xx` responses use exponential backoff with
jitter and honor `Retry-After`. A `403` is renewed only when explicit expiration
metadata or a provider-compatible expired signature response makes renewal
safe; permanent authorization or signature errors remain terminal.

## Progress model

- `processedBytes` counts plaintext bytes consumed or produced.
- `networkBytes` counts transport bytes, including retransmissions and
  encryption overhead.
- `committedBytes` counts bytes durably accepted/completed, never more than the
  logical plaintext total.
- `totalBytes` is nullable for an unknown-length source.
- progress is monotonic per logical byte; retries can increase `networkBytes`
  but cannot increase `committedBytes` beyond 100%.
- browser byte acknowledgements are transport-dependent and documented
  separately from completed/committed progress.

Logs and diagnostics exclude presigned query strings, authorization tokens,
encryption keys, and file contents.

## Compatibility and security

- HTTPS is the default for all transfer and gRPC/gRPC-Web endpoints.
- HTTP/plaintext gRPC require explicit local-test configuration.
- TLS validation, signed headers, redirect behavior, and endpoint policy are not
  silently relaxed.
- Public file/protocol parsing is strict and integer-safe for 64-bit lengths.
- Large values use `Int64`/`fixnum`-safe generated representations in browser
  runtimes; JavaScript number conversion is forbidden unless range-checked.
- The encryption format is versioned separately from protobuf and S3 part
  boundaries.
