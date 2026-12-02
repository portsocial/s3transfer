# Project: S3 Transfer Kit — Production-grade Dart/Flutter S3 transfer library

## 1. Objective

Design, implement, test, benchmark and document a production-grade, open-source library for transferring files and binary data directly between Dart/Flutter applications and S3-compatible object storage using backend-provided presigned URLs.

The library must support:

- Uploading and downloading files and binary data.
- Automatic single-request and multipart uploads.
- Large and multi-gigabyte file transfers.
- Concurrent uploads, downloads and multipart operations.
- Optional client-side authenticated encryption and decryption.
- Native Dart and Flutter applications.
- Flutter Web compiled to both JavaScript and WebAssembly.
- Native Android and iOS background transfers.
- Low and predictable memory consumption.
- Comprehensive automated integration testing against temporary Docker-based S3-compatible servers.

The primary intended use case is temporary file storage and file transfer between users, using private regional S3-compatible buckets, including OVHcloud Object Storage.

The application backend handles authorization, presigned URL generation, encryption key distribution and multipart upload coordination. File contents must travel directly between clients and object storage, never through the application backend.

Build a complete working implementation, not merely a prototype, architecture proposal, code scaffold or demonstration.

Prioritize correctness, security, reliability, maintainability, interoperability and developer experience over minimizing implementation effort.

---

## 2. Project structure

Create a monorepo containing the following components.

### Dart core package: `s3_transfer`

A pure Dart library with no Flutter dependency.

Responsibilities:

- Upload and download orchestration.
- Single PUT uploads.
- Multipart uploads.
- Transfer scheduling and concurrency management.
- Progress reporting.
- Retries and presigned URL renewal.
- Encryption and decryption.
- Data source and destination abstractions.
- Native and browser HTTP transports.
- Pause, resume and cancellation within the current application session.
- Public transfer interfaces and models.

The package must work in Dart CLI applications, Dart server applications and Flutter applications.

### Flutter package: `s3_transfer_flutter`

A Flutter-specific integration package depending on `s3_transfer`.

Responsibilities:

- Flutter-friendly file source and destination adapters.
- Android native background transfer support.
- iOS native background transfer support.
- Application lifecycle integration.
- Native platform communication.
- Platform capability detection.
- Convenient Flutter integration without imposing a particular state management library.

Do not require Riverpod, Bloc, Provider or any other application state management framework.

### Go reference library: `s3transfer-go`

An idiomatic, independently reusable Go module implementing:

- The complete backend transfer authorization protocol.
- S3 presigned URL generation.
- Multipart upload initialization, signing, completion and cancellation.
- Encryption key generation and distribution interfaces.
- The same binary encryption format as the Dart implementation.
- Streaming encryption and decryption.
- Encrypted object size calculations.
- Reference gRPC services.
- S3 integration using AWS SDK for Go v2.
- Integration testing infrastructure using Testcontainers for Go.

The Go library must be usable by third-party Go backend applications independently of the Dart repository.

### Suggested repository layout

```text
/
├── packages/
│   ├── s3_transfer/
│   └── s3_transfer_flutter/
├── proto/
│   └── s3transfer/
│       └── v1/
│           └── transfer.proto
├── go/
│   ├── protocol/
│   ├── encryption/
│   ├── signing/
│   ├── server/
│   ├── cmd/
│   │   └── example-server/
│   └── integration/
├── examples/
│   ├── dart_cli/
│   ├── flutter_app/
│   └── go_backend/
├── integration/
│   ├── native/
│   ├── browser/
│   ├── fixtures/
│   └── test_harness/
├── benchmarks/
├── docs/
├── scripts/
├── .github/workflows/
├── buf.yaml
├── buf.gen.yaml
├── mise.toml
├── AGENTS.md
├── README.md
├── CONTRIBUTING.md
├── SECURITY.md
├── CHANGELOG.md
└── LICENSE
```

Adjust this structure where justified.

Use Apache 2.0 licensing, semantic versioning and an initial version of 0.1.0.

Verify package name availability before preparing publication. Do not actually publish packages without explicit authorization.

---

## 3. Supported platforms

The core library must support:

- Dart VM on Linux.
- Dart VM on Windows.
- Dart VM on macOS.
- Flutter Android.
- Flutter iOS.
- Flutter Linux.
- Flutter Windows.
- Flutter macOS.
- Flutter Web compiled to JavaScript.
- Flutter Web compiled to WebAssembly.

Use conditional imports and platform abstractions.

For browser implementations, use modern Dart interoperability:

- `dart:js_interop`
- `package:web`
- `dart.library.js_interop` conditional imports

Do not use deprecated browser interoperability packages or APIs such as:

- `dart:html`
- `dart:js`
- `dart:js_util`
- `package:js`

Do not introduce dependencies that prevent WebAssembly compilation.

Every dependency must be evaluated for platform compatibility, maintenance status, licensing, security and necessity.

The core package must remain independent of Flutter.

---

## 4. Public API design

Design a clean, idiomatic, strongly typed, null-safe Dart API.

The API should be easy to use for simple transfers while allowing advanced configuration.

Conceptually, the API should support usage similar to:

```dart
final client = S3TransferClient(
  authorizationProvider: authorizationProvider,
  options: const TransferOptions(
    multipartThreshold: 32 * 1024 * 1024,
    preferredPartSize: 16 * 1024 * 1024,
    maxConcurrentPartsPerTransfer: 4,
    maxConcurrentTransfers: 3,
    maxConcurrentRequests: 8,
    maxBufferedBytes: 128 * 1024 * 1024,
  ),
);

final transfer = client.upload(
  source: TransferSource.bytes(data),
  options: const UploadOptions(
    encryption: EncryptionMode.aes256Gcm,
  ),
);

transfer.events.listen((event) {
  // Update application state.
});

final result = await transfer.result;
```

Downloading should be similarly straightforward:

```dart
final transfer = client.download(
  authorization: downloadAuthorization,
  destination: destination,
);

final result = await transfer.result;
```

These examples are conceptual. Improve naming, types and structure where appropriate.

Support:

- Individual transfers.
- Batch transfers.
- Transfer handles.
- Transfer identifiers.
- Transfer state streams.
- Progress streams.
- Aggregate progress.
- Transfer results.
- Typed exceptions.
- Cancellation.
- Pause and resume.
- Priority and scheduling.
- Explicit resource disposal.

Avoid exposing implementation details unnecessarily.

Public APIs must be thoroughly documented with DartDoc and executable examples.

---

## 5. Supported data sources and destinations

### Upload sources

Support:

- `Uint8List`
- `List<int>`
- Native filesystem files.
- `XFile`
- Browser File and Blob objects.
- Streams with a known length.
- Streams with an unknown length.
- Custom random-access data sources.

Provide an abstraction supporting capabilities such as:

- Length discovery.
- Random-access reads.
- Sequential reads.
- Replayability.
- Cancellation.
- Resource cleanup.

Never load an entire large file into memory simply to upload it.

Use ranged reads for native files and Blob slicing for browsers.

Clearly distinguish replayable and non-replayable sources.

For unknown-length and non-replayable streams, implement a safe strategy using bounded buffering and, when necessary, temporary storage. Support staging to temporary files on native platforms and suitable browser storage where available.

When staging is unavailable or insufficient, report an explicit capability or resource error rather than consuming unlimited memory.

Temporary staging data must be removed after completion, cancellation or failure.

Temporary staging is not persistent upload resume.

### Download destinations

Support:

- In-memory byte arrays for appropriately sized objects.
- Native filesystem files.
- Streaming byte consumers.
- Custom writable sinks.
- Browser-supported streaming file destinations.
- Browser Blob-based downloads for suitably sized objects.

Do not require an entire large object to be accumulated in memory.

Use browser filesystem capabilities where available and provide clearly documented fallbacks.

Enforce an explicit configurable size limit for in-memory downloads.

Do not claim unlimited-size browser downloads when browser capabilities do not allow them.

---

## 6. Presigned URL authorization

The Dart library must never require AWS or S3 credentials.

It must not implement AWS Signature Version 4 signing.

Instead, define a pluggable authorization provider interface responsible for communicating with the application's backend.

Support backend operations for:

1. Initializing a transfer.
2. Providing single PUT authorization.
3. Creating multipart uploads.
4. Generating batches of presigned part URLs.
5. Listing successfully uploaded parts.
6. Completing multipart uploads.
7. Aborting multipart uploads.
8. Renewing expired presigned URLs.
9. Providing presigned GET authorization.
10. Providing encryption or decryption keys.

The initial authorization response should contain the applicable information:

- Transfer ID.
- Object identifier.
- Upload strategy.
- Presigned URL or initial batch of presigned part URLs.
- Multipart upload ID when applicable.
- Required HTTP method.
- Required signed headers.
- Expiration timestamp.
- Encryption parameters.
- Encryption key, if encryption is enabled.
- Relevant provider constraints.

Provide a reference gRPC-based authorization provider using the generated Protocol Buffers bindings.

The reference provider must support native gRPC on native platforms and gRPC-Web on browser platforms.

Keep the authorization provider interface independent of gRPC and Protocol Buffers types so applications can implement their own authorization protocols without requiring gRPC.

Support direct use of an already-provided presigned PUT or GET URL without requiring an authorization provider when no additional authorization operations are necessary.

Document that a single ordinary presigned PUT URL cannot be converted into a multipart upload without backend cooperation.

Presigned URLs and required headers must be treated as opaque authorization data.

Do not modify signed paths, query parameters, hostnames or signed headers.

Do not log presigned URLs.

Never add unintended authentication headers, checksums or content encodings that could invalidate signatures.

Allow configurable endpoint security policies.

Require HTTPS by default, with explicit opt-in for local HTTP integration testing.

The application must remain provider-agnostic.

---

## 7. Single PUT and multipart uploads

Automatically select an upload strategy based on the actual transmitted object size.

For encrypted transfers, use the encrypted size, including all encryption metadata and authentication tags.

Default configuration:

| Setting | Default |
|---|---:|
| Multipart threshold | 32 MiB |
| Preferred part size | 16 MiB |
| Concurrent parts per transfer | 4 |
| Concurrent transfers | 3 |
| Global concurrent requests | 8 |
| Buffered data budget | 128 MiB |
| Maximum retry attempts | 5 |
| Progress reporting interval | 200 ms |
| Preferred presigned URL validity | 1 hour |

All settings must be configurable.

### Multipart requirements

Implement the standard S3 multipart lifecycle:

1. Initialize multipart upload.
2. Calculate compliant part sizes.
3. Obtain presigned URLs.
4. Read or encrypt individual parts.
5. Upload parts concurrently.
6. Capture returned ETags.
7. Retry failed parts independently.
8. Reconcile uploaded parts when necessary.
9. Complete the multipart upload.
10. Verify the successful completion response.

Part sizing must automatically respect applicable S3 provider constraints, including:

- Minimum non-final part size.
- Maximum part size.
- Maximum number of parts.
- Maximum object size.
- Maximum single PUT size.

Do not assume that all S3-compatible providers have identical limits.

Provide configurable provider limits and conservative defaults.

Automatically increase part sizes when necessary to stay within the maximum part count.

Use raw binary PUT requests, not HTTP multipart/form-data.

Preserve ETags correctly, including quoting where required.

Do not assume ETags are content hashes.

Complete multipart uploads using correctly ordered part numbers and ETags.

Handle ambiguous completion results, including the possibility of a completion request succeeding remotely while the client loses the response.

The Go backend must correctly handle S3 completion errors, including errors returned in otherwise successful HTTP responses.

### Batch presigning

Support requesting presigned part URLs in configurable batches.

Use lazy prefetching.

Do not obtain thousands of URLs unnecessarily at transfer initialization.

Refresh URLs when they expire or are sufficiently close to expiration.

Repeated URL renewal must not create new multipart upload sessions or change the underlying object identity.

---

## 8. Transfer concurrency and resource management

Implement a global transfer scheduler.

Support:

- Multiple concurrent files.
- Multiple concurrent parts within a file.
- Concurrent uploads and downloads.
- Global HTTP request limits.
- Per-transfer HTTP request limits.
- Global memory budgets.
- Fair scheduling.
- Configurable transfer priorities.
- Optional bandwidth throttling.
- Backpressure.

A large number of queued transfers must not create an unbounded number of open HTTP connections or buffered file chunks.

Use resource permits or an equivalent reliable mechanism to enforce limits.

Account for:

- Plaintext buffers.
- Ciphertext buffers.
- Encryption overhead.
- Retained retry buffers.
- In-flight download buffers.
- Part preparation.
- Transport-specific buffering under library control.

Document additional memory used by the runtime, browser and networking stack outside the library's control.

Avoid excessive copying of byte arrays.

Release permits and resources on every success, failure and cancellation path.

Do not introduce a separate HTTP client for every part unless explicitly justified.

Reuse connections when appropriate.

---

## 9. Reliability and transfer lifecycle

Implement an explicit, well-defined transfer state machine.

Suggested states:

- Queued.
- Preparing.
- Authorizing.
- Transferring.
- Pausing.
- Paused.
- Retrying.
- Finalizing.
- Completed.
- Cancelling.
- Cancelled.
- Failed.

Define legal state transitions and terminal state behavior.

Support:

- Exponential backoff with jitter.
- Configurable retry policies.
- Connection and request timeouts.
- Temporary network interruption recovery.
- HTTP 408, 429 and applicable 5xx retry behavior.
- Respect for Retry-After headers.
- Expired presigned URL detection.
- URL renewal.
- In-session pause and resume.
- Cancellation.
- Idempotent backend operations.
- Safe handling of duplicated requests.
- Recovery from ambiguous part upload results.
- Cleanup of abandoned multipart uploads.

Do not indiscriminately retry every HTTP 403 response. Distinguish expired authorization from permanent authorization or signature errors where possible.

For gRPC authorization operations, define explicit retry behavior based on gRPC status codes, deadlines, cancellation and operation idempotency.

Retrying a part must not corrupt data or invalidate encryption guarantees.

Cancellation must stop scheduling new work and cancel active requests where supported.

Abort remote multipart uploads on explicit cancellation or unrecoverable failure according to a documented cleanup policy.

Allow recovery from network interruptions and pausing within the current application session.

**Persistent resume after application termination or restart is explicitly out of scope.**

Do not implement persistent upload session restoration.

Document how backend lifecycle rules and cleanup jobs can remove orphaned multipart uploads after abnormal application termination.

---

## 10. Progress and observability

Provide progress information for:

- Each transfer.
- Each multipart upload part.
- Each download.
- All active transfers combined.
- Plaintext bytes processed.
- Actual network bytes transmitted.
- Successfully committed bytes.
- Total expected size, when known.
- Current transfer speed.
- Smoothed transfer speed.
- Estimated remaining time.
- Retry counts.
- Active part counts.
- Current transfer state.

Progress semantics must be clearly defined.

Retries must not incorrectly cause logical progress to exceed 100%.

Distinguish network bytes from successfully committed bytes.

Unknown-length streams must support indeterminate progress.

Make progress reporting frequency configurable.

Provide an optional structured logging and diagnostics interface.

Never include sensitive information in logs, errors or diagnostic events, including:

- Encryption keys.
- Presigned URL query strings.
- Authorization tokens.
- File contents.
- Other confidential transfer data.

---

## 11. Optional client-side encryption

Implement optional client-side authenticated encryption using AES-256-GCM.

Encryption must happen before data is sent to S3.

Decryption must happen on the receiving client or in the Go reference library.

The storage provider receives ciphertext only when encryption is enabled.

### Key management

The application backend generates a cryptographically secure, unique 256-bit symmetric key for each encrypted object.

The backend provides the key through the same initial authorization operation that returns the applicable presigned URL or initial multipart authorization and presigned part URLs.

Subsequent URL refresh operations do not need to return the key.

For downloading, the backend supplies the corresponding key together with the presigned GET authorization.

The Dart library must:

- Keep keys in memory only, except unavoidable OS-managed secure handling explicitly documented for background transfers.
- Never store keys in ordinary application preferences.
- Never include keys in URLs.
- Never upload keys to S3.
- Never log keys.
- Release key references promptly when no longer needed.
- Clear mutable key buffers where practical.

Do not promise guaranteed memory zeroization in garbage-collected runtimes.

The backend is responsible for authorization, secure key storage, recipient access control and key retention policies.

The reference backend may use an in-memory key store for testing, but must provide interfaces for production key storage.

Clearly explain that backend-supplied symmetric keys provide client-side encryption against the storage provider, but do not constitute end-to-end encryption against the backend itself.

### Encryption format

Implement a versioned, fully documented, interoperable binary encryption container.

Use independently authenticated encryption chunks so that:

- Large files can be encrypted incrementally.
- Memory usage remains bounded.
- Encryption operations can be parallelized where appropriate.
- Multipart retries can reproduce identical ciphertext.
- Downloads can be decrypted incrementally.
- Corruption can be detected reliably.

Use:

- AES-256-GCM.
- 96-bit nonces.
- 128-bit authentication tags.
- Cryptographically secure randomness.
- Unique nonce derivation for each encryption chunk under a given key.
- Authenticated associated data.
- Authenticated container metadata.
- Explicit format versioning.
- Explicit algorithm identifiers.
- Defined byte ordering.
- Strict parsing and length validation.

Authenticate the file structure, chunk ordering, chunk indices, lengths and final termination so attackers cannot silently reorder, duplicate, remove, append or truncate chunks.

Bind each encrypted stream to its immutable encryption context.

Ensure that empty files are authenticated too.

Define and document safe maximum encryption chunk counts and per-key usage limits.

Encryption chunks and S3 multipart upload parts are separate concepts. Encryption format interpretation must not depend on S3 multipart boundaries.

Do not invent cryptographic primitives. Use established, maintained cryptographic implementations.

Prefer native cryptographic acceleration and browser Web Crypto where suitable.

Use identical container semantics in:

- Native Dart.
- Flutter Android.
- Flutter iOS.
- Flutter Web JavaScript.
- Flutter WebAssembly.
- Go.

### Retry safety

Never reuse an AES-GCM nonce with different plaintext under the same key.

Multipart retries may resend identical ciphertext or safely reproduce it from the same immutable plaintext and encryption context.

Handle source mutation safely.

If a source file changes after encryption or transfer preparation, fail the transfer or restart it with a new encryption context and key.

Do not silently re-encrypt different content under previously used nonces.

### Unknown-length encrypted streams

Support unknown-length inputs through an explicitly designed strategy.

Either use authenticated final framing or stage the input before encryption so its final length is known.

Do not weaken truncation detection or nonce safety to accommodate unknown-length streams.

### Encryption utilities

Provide standalone APIs for:

- Encrypting bytes.
- Decrypting bytes.
- Streaming encryption.
- Streaming decryption.
- Inspecting container metadata safely.
- Calculating encrypted sizes.
- Validating supported format versions.

Encryption and decryption utilities must be usable independently of S3 transfers.

### Cryptographic specification

Create `docs/encryption-format.md` containing a complete implementation-independent specification.

Include:

- Binary layout diagrams.
- Header definitions.
- Field widths.
- Byte ordering.
- Nonce derivation.
- Associated data construction.
- Authentication rules.
- Chunk framing.
- Finalization.
- Size calculations.
- Security assumptions.
- Maximum supported sizes.
- Error conditions.
- Version compatibility rules.
- Deterministic interoperability test vectors.

The specification must be sufficiently detailed for an independent developer to implement a compatible library without reading the Dart or Go source code.

Document the threat model and security limitations.

Do not describe the encryption format as independently audited unless it has actually undergone an independent security audit.

---

## 12. Downloads

Support direct downloads using presigned GET URLs.

Support:

- Streaming downloads.
- Large-file downloads.
- Multiple concurrent downloads.
- Progress reporting.
- Pause and resume within the current session.
- Cancellation.
- Retry policies.
- Presigned GET URL renewal.
- Optional checksum verification.
- Automatic streaming decryption for encrypted objects.

Do not require encryption to be enabled.

Support plain S3 objects as well as objects using the library's encryption format.

For encrypted objects, verify authentication tags before exposing each plaintext chunk.

Detect truncated, corrupted, reordered and otherwise invalid ciphertext.

A download must not be reported as successfully completed until all required integrity and finalization checks succeed.

For filesystem destinations, use temporary output files and atomic publication where supported.

For streaming destinations, clearly document that authenticated chunks may already have been delivered before a subsequent failure is detected.

Clean up incomplete downloads according to a configurable policy.

HTTP Range-based random access into encrypted objects is out of scope for the initial release.

Ordinary streaming downloads and safe restart/retry behavior are required. If efficient byte-range resumption is implemented, verify object identity and destination consistency before resuming.

Never append retry data blindly.

---

## 13. Native mobile background transfers

Implement actual native background transfer functionality in `s3_transfer_flutter`.

An upload or download should be able to continue while:

- The application is minimized.
- The device screen is locked.
- The application is suspended by the operating system.

Persistent resume after application termination, force-close or device restart is not required.

Background execution remains subject to operating system policies, connectivity, resource limits and user settings.

Do not promise behavior that the operating system cannot guarantee.

### Android

Use appropriate native Android background transfer mechanisms.

Evaluate:

- User-initiated data transfer jobs.
- Foreground services of the appropriate type.
- Supported fallback mechanisms for older Android versions.

Select mechanisms according to current Android platform requirements.

Support user-visible notifications where required.

Implement cancellation and progress reporting.

Ensure compatibility with modern Android permission and background execution restrictions.

### iOS

Use native Swift integration and background `URLSession`.

Do not rely solely on Dart isolates, timers or ordinary Dart HTTP clients for background execution.

Use file-backed upload tasks.

For encrypted uploads and byte-array sources, prepare file-backed transfer data where necessary.

Use controlled temporary storage with explicit disk usage limits and cleanup.

### Background orchestration

Design background execution so that multipart scheduling does not depend on Dart code remaining active while the application is suspended.

Address:

- Preparation and staging.
- Presigned URL expiration.
- Native URL renewal.
- Multipart scheduling.
- ETag collection.
- Transfer finalization.
- Download decryption and finalization.
- Application lifecycle transitions.

Provide a native-compatible authorization adapter or a scoped background authorization protocol when additional backend communication is required during suspension.

Ensure compatibility with the reference gRPC authorization protocol where native background execution permits it. Generate native Protocol Buffers and gRPC bindings using Buf where necessary.

Do not assume that ordinary native gRPC calls can continue executing while iOS suspends the application. Explicitly address this constraint when designing background scheduling, presigning and finalization.

Do not give native clients unrestricted S3 credentials.

Document the difference between arbitrary Dart authorization callbacks and background-compatible authorization providers.

Temporary OS task metadata is acceptable when necessary for background execution, but do not expose persistent transfer restoration as a feature.

Define which operations can run while suspended and which may be deferred until the application becomes active.

Never report a background transfer as completed before required S3 finalization and integrity verification.

Keep the implementation as simple as possible without compromising correctness.

Browser background execution guarantees are out of scope.

---

## 14. Go reference library and backend

Create a production-quality, reusable Go module.

Use idiomatic Go practices:

- Context-aware operations.
- Explicit cancellation.
- Typed errors.
- Interfaces for replaceable infrastructure.
- Bounded resource consumption.
- Thorough GoDoc documentation.
- Race-free concurrent execution.

Use AWS SDK for Go v2 for S3 communication and presigning.

The library must support configurable:

- S3 endpoint.
- Region.
- Bucket.
- Credentials provider.
- Path-style versus virtual-hosted addressing.
- Presigned URL validity.
- Provider capabilities.
- Encryption key store.
- Transfer session store.
- Authorization hooks.

Support multiple regional S3 endpoints without requiring changes to the Dart client.

### Reference gRPC API

Implement a documented gRPC API using Protocol Buffers as the canonical, strongly typed, language-independent transfer authorization protocol.

Use a versioned Protocol Buffers package, such as:

```protobuf
syntax = "proto3";

package s3transfer.v1;
```

Define the reference service with RPC operations equivalent to:

```protobuf
service TransferService {
  rpc InitializeTransfer(InitializeTransferRequest)
      returns (InitializeTransferResponse);

  rpc PresignParts(PresignPartsRequest)
      returns (PresignPartsResponse);

  rpc ListParts(ListPartsRequest)
      returns (ListPartsResponse);

  rpc CompleteTransfer(CompleteTransferRequest)
      returns (CompleteTransferResponse);

  rpc AbortTransfer(AbortTransferRequest)
      returns (AbortTransferResponse);

  rpc RenewAuthorization(RenewAuthorizationRequest)
      returns (RenewAuthorizationResponse);

  rpc AuthorizeDownload(AuthorizeDownloadRequest)
      returns (AuthorizeDownloadResponse);
}
```

Add or modify RPC methods where necessary.

Use unary RPCs for authorization and transfer coordination. File contents must not be transmitted through gRPC streams or RPC messages.

Provide:

- Fully documented `.proto` service and message definitions.
- Generated Go Protocol Buffers and gRPC bindings.
- Generated Dart Protocol Buffers and gRPC bindings.
- Stable error codes and appropriate gRPC status codes.
- Protocol versioning.
- Authorization interceptor interfaces.
- Input validation.
- Idempotency handling.
- Batch signing.
- Transfer ownership validation.
- Object size limits.
- Part count limits.
- Expiration handling.
- Cleanup mechanisms.
- Configurable RPC deadlines and cancellation.
- Configurable gRPC message size limits.

Use appropriate Protocol Buffers types:

- `bytes` for binary encryption keys and other binary metadata.
- `uint64` or another appropriate integer type for object sizes and byte offsets.
- `google.protobuf.Timestamp` for expiration timestamps.
- Explicit enums for transfer strategies and encryption algorithms.
- Explicit field presence where absence has a different meaning from a zero or default value.

Ensure that large integer values are handled correctly in Dart, JavaScript and WebAssembly.

Do not introduce lossy integer conversions when processing large object sizes or byte offsets.

The Go reference library must use the official Go gRPC and Protocol Buffers implementations.

Keep transport-independent authorization and signing logic separate from gRPC service handlers.

Applications must be able to reuse the Go library without running the reference gRPC server.

### Buf and Protocol Buffers code generation

Use Buf to manage Protocol Buffers definitions, linting, dependency management, compatibility checking and code generation.

Maintain the Protocol Buffers source files under:

```text
proto/s3transfer/v1/
```

Provide:

- `buf.yaml`
- `buf.gen.yaml`
- `buf.lock` when external Protocol Buffers dependencies are used.

Use Buf to generate all required Protocol Buffers and gRPC bindings.

Generate bindings for:

- Go.
- Dart.
- Kotlin or Java when required by native Android background integration.
- Swift when required by native iOS background integration.

Use pinned, compatible code generation plugin versions.

Prefer locally installed, mise-managed code generation plugins where practical so code generation can run without requiring an external code generation service.

Use the appropriate Go and Dart Protocol Buffers and gRPC generators.

Do not require a separate manually maintained collection of `protoc` commands.

Buf must be the authoritative code generation entry point.

Provide mise tasks for:

```bash
mise run proto:format
mise run proto:lint
mise run proto:generate
mise run proto:breaking
mise run proto:check
```

These tasks should invoke the appropriate Buf operations, including:

- `buf format`
- `buf lint`
- `buf generate`
- `buf breaking`

Configure breaking-change checks against the appropriate previous release or main-branch baseline.

Handle the absence of an existing baseline during initial repository creation explicitly.

Ensure generated bindings are deterministic and reproducible.

Commit generated bindings so library consumers do not need to install Buf or code generation tools to use the published packages.

CI must verify that committed generated code matches the current Protocol Buffers definitions.

Do not manually edit generated code.

Apply appropriate Protocol Buffers compatibility rules:

- Never reuse removed field numbers.
- Reserve removed field numbers and names.
- Avoid incompatible field type changes.
- Maintain stable service and RPC semantics.
- Document intentional breaking changes.

### Native gRPC and browser gRPC-Web compatibility

The reference authorization protocol must work in:

- Native Dart VM.
- Flutter Android.
- Flutter iOS.
- Flutter Web compiled to JavaScript.
- Flutter Web compiled to WebAssembly.

Use native gRPC where supported.

Use gRPC-Web for browser environments.

Provide the required gRPC-Web server adapter or proxy as part of the Go reference server and integration testing infrastructure.

Prefer the simplest maintainable solution that supports the required browser platforms.

Do not introduce a separate REST or HTTP/JSON authorization API merely to accommodate browsers.

Use the same Protocol Buffers message definitions and logical RPC operations across all supported platforms.

Verify that the selected Dart gRPC, gRPC-Web and Protocol Buffers dependencies are compatible with WebAssembly.

If an existing gRPC-Web transport is incompatible with WebAssembly, implement or select a suitable WASM-compatible transport while preserving the generated Protocol Buffers contract.

Do not weaken or remove WebAssembly support to accommodate a particular gRPC dependency.

Configure CORS correctly for cross-origin browser gRPC-Web requests, including required headers and trailers.

Test gRPC status propagation, error handling, metadata, cancellation and deadlines in native and browser environments.

Do not disable browser security controls.

The gRPC-Web adapter must carry only control-plane messages. It must not proxy S3 file uploads or downloads.

### Reference server security

The reference gRPC server must not proxy file contents.

Only control operations, authorization metadata and encryption keys should pass through it.

The backend must not allow clients to complete, abort, renew or download another user's transfer without authorization.

Validate object identifiers and never trust arbitrary client-provided bucket names or object keys.

Use bounded session lifetimes.

Require TLS for production gRPC and gRPC-Web communication.

Permit insecure local connections only through explicit integration test or development configuration.

Never log complete gRPC request or response messages containing encryption keys, presigned URLs or authorization tokens.

The expected application workload uses temporary objects with approximately 24-hour retention.

Provide documentation for:

- One-day S3 object expiration policies.
- Incomplete multipart upload expiration.
- Explicit deletion after successful download.
- Disabled object versioning for temporary storage.
- Backend key and session cleanup.

The core library must not hardcode a 24-hour object TTL.

Lifecycle and retention policy belong to the backend and storage configuration.

### Encryption interoperability

The Go library must implement the same binary encryption container as Dart.

It must independently support:

- Encryption.
- Decryption.
- Streaming encryption.
- Streaming decryption.
- Encrypted size calculation.
- Container parsing.
- Test vector generation.

Use Go's standard cryptographic library where appropriate.

Do not implement Go interoperability by invoking Dart subprocesses.

The Go and Dart cryptographic implementations must be independent and interoperable.

---

## 15. Integration testing architecture

Automated integration testing is a mandatory deliverable.

Tests must start their own temporary S3-compatible servers using Docker.

Docker is guaranteed to be available in the development environment.

Use exclusively:

1. RustFS.
2. LocalStack.

Do not use MinIO.

Do not require real AWS or OVHcloud accounts.

Do not require developers to manually start containers, configure buckets or create credentials.

### Testcontainers for Go

Prefer Testcontainers for Go as the main integration test orchestrator.

The Go test harness should:

1. Start the selected temporary S3 provider.
2. Allocate available host ports dynamically.
3. Wait until the S3 API is operational.
4. Create temporary private buckets.
5. Configure provider-specific CORS behavior.
6. Start the Go reference gRPC authorization backend, including its gRPC-Web endpoint.
7. Start the browser application server when needed.
8. Launch Dart native tests or browser integration tests.
9. Validate uploaded objects independently through the Go S3 client.
10. Collect test results and diagnostics.
11. Terminate processes and remove containers, networks and volumes.

Use actual S3 API readiness checks rather than arbitrary sleep durations.

Use pinned, verified Docker image versions.

Do not use mutable `latest` tags.

Select a verified authentication-free LocalStack Community image as the default. Newer LocalStack images may require an authentication token.

Allow optional image overrides and authentication tokens through environment variables.

The default integration suite must run without commercial subscriptions, external accounts or cloud credentials.

Use temporary, randomly generated test credentials where supported.

Ensure the test harness works correctly when multiple test executions run concurrently.

Implement cleanup on normal completion, test failures, subprocess failures and supported interruption signals.

Use Testcontainers resource cleanup mechanisms as appropriate.

Never reuse production buckets or credentials.

---

## 16. Required automated test environments

The complete integration suite must execute against both RustFS and LocalStack in the following environments.

| Environment | Required |
|---|---|
| Native Dart VM on Linux | Yes |
| Flutter Web JavaScript in Chrome | Yes |
| Flutter WebAssembly in Chrome | Yes |

This produces six required integration combinations.

All three execution environments must exercise actual application code transferring actual binary data against the running S3 server.

Do not substitute mocked HTTP requests for integration tests.

The reference authorization provider must communicate with the actual Go reference gRPC backend during integration testing.

### Native tests

Run tests using the actual Dart VM on Linux.

Exercise native file streams, temporary files, byte arrays, stream sources, native transport and cryptographic implementations.

Exercise native gRPC authorization using the generated Dart bindings.

### Browser tests

Build and serve a real Flutter Web test application.

Test both:

```bash
flutter build web
flutter build web --wasm
```

Run the resulting applications in actual headless Chrome.

Use Playwright, Chrome DevTools Protocol or another reliable browser automation framework.

Verify that the WebAssembly application is actually executing Dart compiled to WebAssembly.

The WASM integration tests must fail if Flutter falls back to JavaScript.

Use an explicit application-level runtime indicator, such as the `dart2wasm` compile-time environment flag, together with browser diagnostics where appropriate.

Serve the application with correct MIME types and security headers.

The browser application and S3 endpoint must use separate origins so that real CORS behavior is exercised.

Exercise actual gRPC-Web authorization requests from both the JavaScript and WebAssembly Flutter applications.

Configure and test gRPC-Web CORS independently of S3 CORS.

Do not:

- Disable Chrome web security.
- Disable CORS enforcement.
- Use browser flags that bypass security checks.
- Route all S3 transfers through a same-origin application proxy to avoid CORS.

Configure CORS correctly, including exposure of ETag and other required headers.

Test browser file inputs, Blob slicing, upload progress, download streaming and browser encryption/decryption.

Verify that the actual Flutter application is transferring files, not a separate JavaScript-only uploader.

### Mobile testing

Keep mobile platform testing separate from the mandatory Linux integration matrix.

Provide:

- Android build verification.
- Native Android unit tests where practical.
- Optional Android emulator smoke tests.
- iOS build verification on GitHub Actions hosted macOS runners.
- Native iOS unit tests where practical.
- Optional iOS simulator smoke tests.
- A manual physical-device background transfer validation checklist.

Do not require developers to own macOS hardware.

Do not require Docker on the macOS CI runner.

Use mocked native transport dependencies or a simple reference test service for mobile smoke tests where appropriate.

Clearly distinguish automated verification from physical-device validation.

Do not claim that mobile suspension or lock-screen behavior has been verified when only compilation or simulator tests have been performed.

---

## 17. Test cases

Implement comprehensive unit, integration, interoperability, regression and stress tests.

### Required file sizes

Test at least:

- 0 bytes.
- 1 byte.
- 50 KB — exactly 50,000 bytes.
- 5 MB — exactly 5,000,000 bytes.
- 5 MiB.
- 32 MiB minus one byte.
- Exactly 32 MiB.
- 32 MiB plus one byte.
- 128 MiB.
- 5 GiB in the large-file stress suite.
- At least 10 GiB in the extended stress suite.

Include additional boundaries for:

- Encryption chunk sizes.
- Multipart part sizes.
- Final partial chunks.
- Exact multiples of encryption chunks.
- Exact multiples of multipart parts.
- Encryption overhead changing the selected upload strategy.
- Maximum supported part counts.

Test both encrypted and unencrypted transfers.

Use deterministic pseudo-random test data.

Do not rely exclusively on zero-filled or highly compressible data.

Generate large fixtures incrementally rather than allocating entire multi-gigabyte arrays in memory.

### Basic functionality

Test:

- Single PUT upload.
- Automatic multipart upload.
- Manual upload configuration.
- Direct presigned URL upload.
- Direct presigned URL download.
- File-to-file transfers.
- Byte-array transfers.
- Stream uploads.
- Unknown-length streams.
- Browser Blob uploads.
- Concurrent file transfers.
- Concurrent part transfers.
- Aggregate progress.
- Download streaming.
- Encryption and decryption.

### Reliability

Test:

- Failed individual parts.
- Temporary connection failures.
- HTTP timeouts.
- HTTP 408.
- HTTP 429.
- HTTP 500, 502, 503 and 504.
- Expired presigned URLs.
- URL renewal.
- Invalid signatures.
- Missing required signed headers.
- Pause and resume.
- Cancellation.
- Cancellation during initialization.
- Cancellation during encryption.
- Cancellation during active transfer.
- Cancellation during retry delays.
- Cancellation during completion.
- Ambiguous upload results.
- Duplicate backend requests.
- Completion failure.
- Aborted multipart cleanup.
- Resource cleanup after errors.
- Concurrent state transitions.
- Source file mutation.
- Destination write failures.
- Insufficient temporary disk space.

Use deterministic fault injection through test transports, backend hooks or a suitable network fault injection proxy.

Where practical, exercise real network failures against the actual S3 servers.

Ensure fault injection does not accidentally invalidate signed hosts, paths or query parameters.

Document differences in S3 provider behavior, including providers that do not strictly validate signatures or expiration.

Do not silently treat an unsupported provider behavior as a passing security test.

### Browser-specific tests

Test:

- Correct CORS configuration.
- Incorrect CORS configuration.
- Missing ETag exposure.
- Real cross-origin uploads.
- Real cross-origin downloads.
- Required signed HTTP headers.
- Upload progress.
- Blob slicing.
- Browser file handling.
- Browser stream cancellation.
- JavaScript/WASM compatibility.
- Large-file memory behavior.
- Browser temporary storage cleanup.
- WebAssembly fallback detection.

### gRPC and Protocol Buffers tests

Test:

- All reference authorization RPC methods.
- Native Dart gRPC communication with the Go backend.
- Flutter Web JavaScript gRPC-Web communication with the Go backend.
- Flutter WebAssembly gRPC-Web communication with the Go backend.
- Protocol Buffers serialization and deserialization.
- Binary encryption key interoperability.
- Large integer values and byte offsets.
- RPC deadlines and cancellation.
- Retryable and non-retryable gRPC status codes.
- Authentication metadata.
- Unauthorized transfer access.
- Duplicate and idempotent RPC requests.
- Malformed or invalid messages.
- gRPC-Web CORS behavior.
- gRPC status and trailer propagation.
- Protocol Buffers code generation reproducibility.
- Protocol Buffers breaking-change detection.

Verify that no file contents pass through the gRPC authorization backend.

### Encryption security tests

Test:

- Incorrect encryption keys.
- Corrupted headers.
- Corrupted ciphertext.
- Corrupted authentication tags.
- Truncated objects.
- Appended data.
- Reordered chunks.
- Duplicated chunks.
- Missing chunks.
- Invalid chunk sizes.
- Unsupported versions.
- Invalid algorithm identifiers.
- Malformed length fields.
- Integer overflow conditions.
- Invalid nonce-related parameters.
- Empty encrypted objects.
- Unknown-length encrypted streams.
- Retry ciphertext consistency.
- Source mutation and nonce safety.

Use published AES-GCM known-answer tests in addition to container-specific tests.

Add fuzz testing for the Go container parser.

Add suitable property-based or randomized parser tests for Dart.

---

## 18. Cross-language cryptographic interoperability

Cryptographic interoperability is a mandatory acceptance criterion.

Verify the following combinations:

| Encryption implementation | Decryption implementation |
|---|---|
| Go | Native Dart |
| Go | Flutter Web JavaScript |
| Go | Flutter WebAssembly |
| Native Dart | Go |
| Flutter Web JavaScript | Go |
| Flutter WebAssembly | Go |
| Native Dart | Flutter Web JavaScript |
| Native Dart | Flutter WebAssembly |
| Flutter Web JavaScript | Flutter WebAssembly |
| Flutter WebAssembly | Flutter Web JavaScript |

Test deterministic, version-controlled binary fixtures.

Include:

- Fixed test keys.
- Fixed encryption contexts.
- Expected binary headers.
- Expected ciphertext.
- Expected authentication tags.
- Expected encrypted sizes.
- Expected decrypted content.

Fixed keys and deterministic randomness are allowed only in controlled test contexts.

Production key and nonce generation must use secure randomness and the documented safe derivation scheme.

Do not expose an unsafe deterministic nonce configuration through the normal production API.

For actual S3 integration tests:

- Upload encrypted objects using Dart and decrypt them independently using Go.
- Upload encrypted objects using Go and download/decrypt them using Dart.
- Verify that stored ciphertext is not equal to plaintext.
- Verify that plaintext SHA-256 digests match after decryption.
- Verify that failed authentication prevents successful transfer completion.

Byte-for-byte content integrity is mandatory.

---

## 19. Performance and memory requirements

Design the library for multi-gigabyte transfers.

Memory usage must depend primarily on configured concurrency and buffer sizes, not total file size.

Default managed buffer budget: 128 MiB.

Implement instrumentation to measure:

- Active buffered bytes.
- Peak library-managed buffered bytes.
- Process memory usage where available.
- Browser memory usage where available.
- Active HTTP requests.
- Maximum concurrent requests.
- Upload throughput.
- Download throughput.
- Encryption throughput.
- Decryption throughput.
- CPU usage where practical.
- Retry overhead.

Do not confuse the configured library buffer budget with total process RSS or browser memory.

Test the managed memory budget automatically.

Add separate benchmarks for:

- Single PUT.
- Multipart upload.
- Concurrent file uploads.
- Plain downloads.
- Encrypted uploads.
- Encrypted downloads.
- Go encryption.
- Native Dart encryption.
- Browser JavaScript encryption.
- Browser WebAssembly encryption.

Benchmark various part sizes, including:

- 8 MiB.
- 16 MiB.
- 32 MiB.
- 64 MiB.

Benchmark several concurrency settings.

Measure performance rather than assuming that a particular chunk size or concurrency setting is optimal.

Document the benchmark environment and methodology.

Use measured results to refine defaults when justified.

Do not fabricate benchmark results.

---

## 20. Security requirements

Treat this library as security-sensitive infrastructure.

Implement secure defaults.

Requirements include:

- No S3 credentials on clients.
- HTTPS by default.
- TLS for production gRPC and gRPC-Web authorization.
- Explicit local HTTP and insecure gRPC testing configuration.
- No certificate validation bypasses.
- No secret logging.
- No implicit forwarding of authorization credentials.
- No unexpected redirects for signed requests.
- Safe URI and header validation.
- Secure encryption key generation.
- Nonce uniqueness.
- Authentication before successful decryption.
- Strict binary format parsing.
- Integer overflow protection.
- Bounded memory and disk usage.
- Secure temporary storage.
- Cleanup of plaintext and ciphertext staging files.
- Cancellation-safe resource handling.
- Safe error handling.

Document that presigned URLs are bearer capabilities and are not inherently single-use.

Document limitations around revocation and expiry.

Do not implement custom cryptographic primitives.

Use appropriate dependency vulnerability checks.

Review dependencies for license compatibility.

Provide a threat model covering:

- Untrusted object storage.
- Malicious or corrupted ciphertext.
- Untrusted input files.
- Leaked presigned URLs.
- Unauthorized backend requests.
- Resource exhaustion.
- Replay and duplicate requests.
- Interrupted transfers.
- Source mutation.
- Mobile background staging.
- Browser storage limitations.

---

## 21. Testing quality requirements

Require at least 95% line coverage of the platform-independent Dart core.

Report coverage accurately.

Do not inflate coverage by excluding complex implementation files or writing meaningless tests.

Exclude generated code only where justified.

Also measure and report Go test coverage.

Use:

- Unit tests.
- Integration tests.
- Cryptographic known-answer tests.
- Interoperability tests.
- Fuzz tests.
- Regression tests.
- Concurrency tests.
- Stress tests.

Run the Go race detector against applicable packages.

Use deterministic synchronization rather than timing-sensitive sleeps in tests.

Test concurrency limits directly.

Test for resource leaks and unreleased permits.

Ensure that errors from asynchronous tasks are not silently discarded.

Use stable, actionable test failure messages.

Do not skip failing tests merely to obtain a successful CI result.

Maintain a documented provider capability matrix for RustFS and LocalStack.

---

## 22. Developer experience

Use mise as the project's primary toolchain manager, tool version manager and task runner.

Do not use a Makefile or require GNU Make.

Maintain a version-controlled root `mise.toml` containing toolchain definitions, pinned tool versions, environment configuration and task definitions.

### Tool installation and version management

Use mise to install and pin all applicable development tools, including:

- Flutter SDK.
- Dart SDK, using a version compatible with the pinned Flutter SDK.
- Go.
- Buf.
- Protocol Buffers code generation plugins.
- Go gRPC code generation plugins.
- Dart Protocol Buffers and gRPC code generation plugins.
- Node.js if required by the browser automation infrastructure.
- Browser automation tools where supported.
- Go linting tools.
- Other required development utilities.

Use supported mise backends and registry entries.

Verify that every configured tool can actually be installed through the selected mise backend.

For tools requiring specialized installation, provide a reproducible mise task that installs the exact pinned version.

Avoid requiring developers to manually install language runtimes or code generation plugins.

Do not configure conflicting Dart SDK versions. Ensure that standalone Dart commands and Flutter commands use mutually compatible SDKs.

Use the Flutter SDK's bundled Dart SDK where appropriate.

Pin exact tool versions rather than floating major versions or mutable `latest` tags.

Pin code generation plugin versions and ensure they are compatible with the runtime dependencies used by generated code.

Use language-specific dependency lockfiles where appropriate.

Pin Docker container image versions separately as required by the integration testing infrastructure.

Docker is an existing development environment prerequisite.

Platform-specific dependencies that cannot reasonably be managed by mise, such as Xcode, may remain external prerequisites. Document these clearly.

### mise task definitions

Provide simple mise tasks that execute the complete development workflow.

Suggested commands:

```bash
mise install
mise run bootstrap
mise run format
mise run lint
mise run test
mise run test-unit
mise run test-integration
mise run test-native
mise run test-web-js
mise run test-web-wasm
mise run test-rustfs
mise run test-localstack
mise run test-crypto
mise run test-interop
mise run test-stress
mise run test-stress-extended
mise run benchmark
mise run coverage
mise run verify
```

Additionally, provide Protocol Buffers tasks:

```bash
mise run proto:format
mise run proto:lint
mise run proto:generate
mise run proto:breaking
mise run proto:check
```

Adapt the command structure as necessary.

Define task dependencies using mise's task dependency mechanisms where appropriate.

For example:

- Bootstrap installs required project dependencies and prepares the development environment.
- Protocol Buffers generation uses the pinned Buf and code generation plugins.
- Integration tests depend on required builds and generated bindings.
- Verification runs formatting checks, linting, Protocol Buffers compatibility checks, tests and other release-readiness checks.

Avoid running expensive tasks unnecessarily when their inputs have not changed.

Use task input and output tracking where appropriate.

Keep individual tasks independently runnable.

Provide clear task descriptions so developers can discover available commands using:

```bash
mise tasks
```

Use dedicated scripts or Go-based orchestration for complex tasks rather than embedding large, difficult-to-maintain shell scripts in `mise.toml`.

Ensure those scripts are invoked through mise tasks.

A developer should be able to clone the repository, install mise, have Docker running and execute the integration suite without manually configuring external services.

The expected initial setup should be approximately:

```bash
mise trust
mise install
mise run bootstrap
mise run test-integration
```

Document the purpose of `mise trust` and instruct developers to review repository configuration before trusting it.

Use a Go-based test runner where practical to minimize shell-specific orchestration.

Provide useful diagnostics if required tooling is unavailable.

Do not assume fixed host ports.

Pin toolchain and dependency versions appropriately.

Document the minimum supported Dart, Flutter and Go versions.

---

## 23. Continuous integration

Create GitHub Actions workflows for:

### Required Linux workflow

Use mise to install the pinned development toolchain and execute project tasks.

Use the same `mise.toml` configuration and task definitions in local development and CI.

Do not maintain separate, potentially divergent toolchain versions in GitHub Actions workflows.

Use the official mise GitHub Action where appropriate and pin its version securely.

The workflow must include:

- Dart formatting.
- Flutter formatting.
- Dart static analysis.
- Flutter static analysis.
- Go formatting.
- Go vet and appropriate linting.
- Buf formatting checks.
- Buf linting.
- Buf breaking-change detection.
- Verification that generated Protocol Buffers and gRPC bindings are up to date.
- Dart unit tests.
- Go unit tests.
- Go race detection.
- Cryptographic interoperability tests.
- RustFS integration tests.
- LocalStack integration tests.
- Native Dart VM integration tests.
- Chrome JavaScript integration tests.
- Chrome WebAssembly integration tests.
- Coverage reporting.
- Package publication dry runs.

Use an appropriate CI matrix and caching strategy.

### Scheduled or manually triggered stress workflow

- 5 GiB transfers.
- 10 GiB or larger transfers.
- Concurrent large-file transfers.
- Encryption benchmarks.
- Memory regression tests.
- Extended fuzz testing.

Avoid making every small pull request unnecessarily expensive.

### Optional mobile workflow

- Android build verification.
- Android emulator smoke tests where practical.
- iOS compilation using GitHub-hosted macOS runners.
- iOS simulator smoke tests where practical.

Keep macOS-specific workflows independent of the Docker-based integration suite.

### Release workflow

Prepare release automation, changelog generation and version validation.

Do not publish to pub.dev automatically without appropriate explicit release authorization and configured credentials.

Pin GitHub Actions versions securely.

---

## 24. Documentation

Produce comprehensive English documentation.

At minimum:

```text
README.md
docs/getting-started.md
docs/architecture.md
docs/public-api.md
docs/backend-protocol.md
docs/grpc-api.md
docs/protobuf-code-generation.md
docs/encryption-format.md
docs/security-model.md
docs/multipart-uploads.md
docs/downloads.md
docs/background-transfers.md
docs/browser-support.md
docs/wasm-support.md
docs/memory-management.md
docs/retry-semantics.md
docs/provider-compatibility.md
docs/ovhcloud-configuration.md
docs/testing.md
docs/benchmarks.md
docs/troubleshooting.md
docs/release-process.md
```

Include clear examples for:

- Uploading bytes.
- Uploading a native file.
- Uploading a browser-selected file.
- Automatic multipart uploads.
- Multiple concurrent uploads.
- Downloading bytes.
- Downloading large files.
- Encrypted uploads.
- Encrypted downloads.
- Integrating a custom backend.
- Using the Go reference backend.
- Using native gRPC authorization.
- Using browser gRPC-Web authorization.
- Generating Protocol Buffers and gRPC bindings with Buf.
- Using a single presigned URL directly.
- Handling cancellation.
- Pause and resume.
- Listening to progress.
- Configuring memory limits.
- Configuring browser CORS.
- Using OVHcloud regional endpoints.
- Enabling Android and iOS background transfers.
- Installing and pinning development tools using mise.
- Running integration tests using mise tasks.

Document all important platform limitations and security assumptions.

Provide an explicit feature support matrix for every supported platform.

Include architecture and sequence diagrams using Mermaid where appropriate.

Explain the distinction between:

- Transfer data and control operations.
- Encryption chunks and S3 multipart parts.
- Presigned URL expiry and object TTL.
- Client-side encryption and true end-to-end encryption.
- Logical transfer progress and actual network traffic.
- In-session resume and persistent resume.
- OS-managed background transfers and ordinary Dart execution.

---

## 25. Example applications

Create a functional Flutter demonstration application supporting:

- File selection.
- Uploading files.
- Uploading generated byte arrays.
- Multiple simultaneous transfers.
- Downloading files.
- Encryption toggle.
- Per-transfer progress.
- Aggregate progress.
- Speed and ETA.
- Pause.
- Resume.
- Cancel.
- Error display.
- Transfer configuration.
- Background transfer capabilities on supported platforms.

The example must work on mobile and web.

Keep UI design simple and focus on demonstrating the library.

Do not require unnecessary UI frameworks.

Create a Dart CLI example demonstrating native uploads and downloads.

Create a Go backend example that runs the reference gRPC authorization server, including gRPC-Web support.

Create Go encryption and decryption examples.

Examples must use the actual public library APIs.

---

## 26. Code quality standards

Use modern, idiomatic Dart and Go.

Requirements:

- Strict static analysis.
- Null safety.
- Strong typing.
- Immutable configuration objects where appropriate.
- Explicit ownership of resources.
- Dependency injection where beneficial.
- Clear abstraction boundaries.
- Small, testable components.
- Predictable error semantics.
- Documented concurrency behavior.
- Minimal external dependencies.
- No duplicated implementations without justification.
- No unnecessary global mutable state.
- No unnecessary Flutter dependencies in the core package.

Favor simple and maintainable solutions.

Do not overengineer abstractions merely for theoretical extensibility.

Use established packages and standard library functionality when they satisfy requirements.

Review every dependency for WASM compatibility if used by the core package.

Avoid experimental or unmaintained dependencies when reliable alternatives exist.

Use established cryptographic libraries rather than implementing AES or GCM yourself.

No unresolved compiler warnings or static analysis errors.

No placeholder implementations in required functionality.

No undocumented TODOs for essential production behavior.

---

## 27. Explicitly out of scope

Do not implement the following unless necessary for a required feature:

- Persistent transfer restoration after application restart.
- Guaranteed transfer continuation after user force-close.
- Guaranteed transfer continuation after device reboot.
- A complete user authentication system.
- A complete file-sharing application.
- A production key management service.
- A general-purpose S3 administration SDK.
- Client-side AWS Signature Version 4.
- S3 credential distribution to clients.
- Server-proxied file transfer.
- Cross-region replication.
- Browser background execution guarantees.
- Random-access HTTP Range decryption.
- Kubernetes deployment infrastructure.
- MinIO testing.
- Actual publication to package repositories.

Keep the project focused on reliable direct transfers using presigned URLs.

---

## 28. Implementation process

Work autonomously through the project.

### Phase 1 — Architecture and feasibility

Inspect the existing repository.

Review current official documentation for:

- Dart.
- Flutter.
- Flutter WebAssembly.
- Browser networking and Web Crypto.
- S3 multipart uploads.
- AWS SDK for Go v2.
- gRPC.
- gRPC-Web.
- Protocol Buffers.
- Buf.
- mise.
- RustFS.
- LocalStack.
- Testcontainers for Go.
- Android background execution.
- iOS background URLSession.

Verify important dependencies and platform capabilities.

Record significant architectural decisions.

Define the backend protocol, public API and encryption format before implementing complex behavior.

Create the initial `mise.toml`, pin development tools and establish reproducible tool installation.

Create an implementation plan with measurable acceptance criteria.

### Phase 2 — Testing infrastructure and Go reference implementation

Implement the Go reference library and gRPC signing backend.

Define the Protocol Buffers services and messages.

Configure Buf and generate the Go and Dart Protocol Buffers and gRPC bindings.

Implement the Docker integration test harness.

Verify both RustFS and LocalStack are operational.

Implement the encryption specification and Go reference encryption library.

Create interoperability fixtures.

### Phase 3 — Dart core

Implement source and destination abstractions.

Implement native and browser transports.

Implement single PUT uploads.

Implement downloads.

Implement multipart orchestration.

Implement scheduler and resource management.

Implement reliability and progress handling.

Implement encryption and decryption.

Implement the reference gRPC authorization provider.

### Phase 4 — Browser compatibility

Implement browser-specific file and transport behavior.

Implement and verify browser gRPC-Web authorization.

Build and run actual Flutter JavaScript and WebAssembly applications.

Resolve all compatibility issues.

Verify actual WASM execution.

### Phase 5 — Flutter integration and mobile background transfers

Implement Flutter adapters.

Implement Android background transfer support.

Implement iOS background transfer support.

Create mobile build and smoke test workflows.

Document platform limitations accurately.

### Phase 6 — Reliability and performance

Complete failure injection tests.

Complete interoperability tests.

Complete large-file tests.

Measure memory consumption and throughput.

Resolve race conditions and resource leaks.

Perform a security-focused code review.

### Phase 7 — Documentation and release readiness

Complete API documentation.

Complete examples.

Complete provider documentation.

Complete mise task definitions and CI workflows.

Verify Protocol Buffers compatibility and generated code reproducibility.

Run package publication dry runs.

Verify all acceptance criteria.

Do not stop after creating the implementation plan.

Execute the implementation and testing phases.

If a requirement cannot be satisfied, investigate alternatives, document the blocker and implement the strongest justified solution.

Do not silently remove or weaken requirements.

---

## 29. Definition of done

The project is considered ready for its initial release only when:

- The pure Dart core package works independently of Flutter.
- The Flutter integration package is implemented.
- The Go reference library is reusable independently.
- Single PUT uploads work.
- Automatic multipart uploads work.
- Concurrent transfers work.
- Large-file transfers use bounded library-managed memory.
- Direct presigned GET downloads work.
- Optional AES-256-GCM encryption works.
- Dart and Go encryption implementations interoperate.
- In-session pause, resume and cancellation work.
- Retry and presigned URL renewal behavior is tested.
- The reference gRPC authorization API is implemented and tested.
- Native Dart gRPC authorization works.
- Flutter Web JavaScript gRPC-Web authorization works.
- Flutter WebAssembly gRPC-Web authorization works.
- Protocol Buffers definitions are managed through Buf.
- Go and Dart bindings are generated reproducibly using Buf.
- Protocol Buffers linting and applicable breaking-change checks pass.
- Browser JavaScript integration tests pass.
- Browser WebAssembly integration tests pass and verify actual WASM execution.
- Native Dart Linux integration tests pass.
- RustFS integration tests pass.
- LocalStack integration tests pass.
- Integration tests automatically provision and destroy their own Docker infrastructure.
- The required 50 KB, 5 MB and other file-size tests pass.
- The 5 GiB stress suite passes.
- The extended 10+ GiB stress suite exists and its actual execution status is reported.
- Data integrity checks pass.
- Encryption tampering and corruption tests pass.
- Managed buffer and concurrency limits are verified.
- Platform-independent Dart core coverage is at least 95%.
- Go concurrency tests pass under the race detector.
- Static analysis reports no unresolved issues.
- Required examples compile and work.
- Package publication dry runs succeed.
- Development tools are installed and version-pinned through mise wherever applicable.
- Development, testing, benchmarking and verification commands are available as mise tasks.
- Local development and CI use the same pinned toolchain and task definitions.
- Documentation is complete.
- CI workflows are functional.
- Mobile background transfer implementations and verification status are documented.
- Known limitations are accurately disclosed.
- No secrets or credentials are committed.
- No required functionality is represented solely by placeholders.

Passing Linux and browser tests does not establish that physical-device background execution is verified.

Do not label untested platform functionality as fully production-verified.

---

## 30. Final implementation report

After completing the work, provide a report containing:

1. Implemented functionality.
2. Repository and package structure.
3. Important architectural decisions.
4. Dependencies and reasons for selecting them.
5. Public API examples.
6. Commands for running the project using mise.
7. Actual test execution results.
8. Results for each S3 provider and runtime combination.
9. Test coverage reports.
10. Cryptographic interoperability results.
11. Measured benchmark results.
12. Measured memory consumption.
13. Mobile platform verification status.
14. Known limitations.
15. Remaining risks.
16. Release readiness assessment.

Explicitly distinguish:

- Implemented and tested.
- Implemented but not tested in the current environment.
- Partially implemented.
- Not implemented.
- Blocked by an external dependency or platform restriction.

Never fabricate passing tests, benchmark results, coverage percentages, compatibility claims or security guarantees.

The final deliverable must be maintainable, thoroughly tested, well documented and suitable for real-world adoption.

Start by inspecting the repository and establishing the architecture, then proceed with implementation.

