# Public Dart API

This document fixes the public intent before implementation. Names may be
refined while V0.1.0 is pre-release, but these capabilities and trust boundaries
are required.

## Basic upload

```dart
final client = S3TransferClient(
  authorizationProvider: backendAuthorization,
  transport: transferTransport,
  options: const TransferOptions(
    multipartThreshold: 32 * 1024 * 1024,
    preferredPartSize: 16 * 1024 * 1024,
    maxConcurrentPartsPerTransfer: 4,
    maxConcurrentTransfers: 3,
    maxConcurrentRequests: 8,
    maxBufferedBytes: 128 * 1024 * 1024,
  ),
);

final transfer = await client.upload(
  TransferRequest.upload(
    source: TransferSource.bytes(data),
    encryption: const EncryptionOptions.aes256Gcm(),
  ),
);

transfer.events.listen(handleTransferEvent);
final result = await transfer.result;
```

## Direct presigned upload

An application that already has a complete presigned single-PUT capability does
not need an authorization provider:

```dart
final transfer = await client.upload(
  TransferRequest.directUpload(
    source: TransferSource.bytes(data),
    authorization: PresignedUpload(
      url: uploadUrl,
      headers: signedHeaders,
      expiresAt: expiration,
      maxBytes: data.length,
    ),
  ),
);
```

A direct presigned PUT cannot be promoted to multipart without backend
cooperation.

## Download

```dart
final transfer = await client.download(
  TransferRequest.download(
    authorization: downloadAuthorization,
    destination: destination,
    expectedSha256: expectedDigest,
  ),
);

final result = await transfer.result;
```

## Batches and aggregate progress

```dart
final batch = client.batch([
  firstUploadRequest,
  secondUploadRequest,
  firstDownloadRequest,
]);

batch.events.listen(handleBatchEvent);
final results = await batch.results;
```

Batch pause, resume, and cancellation apply to its component transfers. Batch
progress reports aggregate logical totals, committed totals, network totals, and
active/completed/failed/cancelled counts.

## Core contracts

### `S3TransferClient`

Responsible for construction-time dependency injection and scheduling:

- `upload(TransferRequest)` and `download(TransferRequest)`;
- `batch(Iterable<TransferRequest>)`;
- aggregate events/state;
- explicit `close()` that stops admission and releases owned resources; and
- idempotent disposal.

The client defaults to secure HTTPS and conservative bounded concurrency.

### `TransferRequest`

A validated, immutable description of intent. Uploads select exactly one
authorization mechanism:

- an `AuthorizationProvider` round trip, or
- a complete direct single-PUT capability.

Downloads likewise select backend authorization or a complete direct GET
capability. Required metadata and checksums that affect a signature are fixed
before authorization and cannot be silently changed afterward.

### `TransferSource`

The source supplies:

- a nullable logical byte length;
- stable content metadata;
- `open()` and, for replayable sources, deterministic `openRange()` streams; and
- explicit replayability/cancellation information.

Unknown-length sources are allowed but cannot be encrypted by a format that
depends on a missing final length. They either use an authenticated final frame
or a documented staging adapter.

### `TransferDestination`

The destination creates a sink with:

- append/commit/abort lifecycle;
- backpressure through the stream consumer;
- an optional random-access operation for documented partial-download behavior;
  and
- secure cleanup on failure/cancellation.

### `TransferAuthorizationProvider`

This abstraction has no generated protobuf or gRPC types. It supports:

- initialize upload;
- fetch/presign part batches;
- list committed parts;
- complete upload;
- abort upload;
- renew upload/download authorization; and
- authorize download.

The returned capabilities include transfer identity, object identity, strategy,
method, opaque URL and required headers, expiry, upload/part limits, and optional
encryption parameters/key. Keys are `List<int>` data only as long as their use
requires, are never logged, and are not persisted by the library.

Providers that require backend finalization after a single PUT can supply
`completeSinglePut` in `UploadInitialization.single`. The client awaits it
after a successful PUT and before reporting the transfer complete.

`GrpcTransferAuthorizationProvider.native` owns a native gRPC channel.
`GrpcTransferAuthorizationProvider.web` owns a browser gRPC-Web channel.
Both map the same protobuf RPCs into the backend-neutral provider interface,
validate protocol shapes, copy sensitive key data, sanitize gRPC failures, and
are explicitly closed by their caller. Browser code does not proxy file bytes
through the authorization endpoint.

### `TransferHandle`

Every started transfer exposes:

- stable transfer ID;
- `state` and a broadcast `states` stream;
- broadcast `events` and `progress` streams;
- a single `result` future;
- idempotent `pause()`, `resume()`, and `cancel()`; and
- safe behavior for calls made after a terminal state.

Progress and terminal events occur before the result future completes. Terminal
errors are typed and preserve a stable machine-readable error code.

## Error model

Public failures use one error hierarchy:

- `TransferConfigurationException`: invalid options or impossible dependencies;
- `TransferAuthorizationException`: denied, expired, malformed, or unavailable
  backend authorization;
- `TransferHttpException`: transport/status failure with a sanitized target and
  response summary;
- `TransferSourceException` / `TransferDestinationException`;
- `TransferEncryptionException`;
- `TransferCancelledException`; and
- `TransferCapacityException` for scheduler/resource policy failures.

Exception string forms never include presigned query data, headers containing
secrets, encryption keys, or file contents.

## Disposable behavior

`S3TransferClient.close()`:

1. rejects new transfers;
2. cancels or drains admitted transfers according to configured policy;
3. waits for active cleanup;
4. closes owned transports/schedulers; and
5. completes.

Calling `close()` more than once is safe.
