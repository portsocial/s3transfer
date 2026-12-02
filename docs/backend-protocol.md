# Backend Authorization Protocol

## Purpose

The application backend is the trust and signing authority. It validates user
identity, object access, quotas, object size, multipart count, key policy, and
presigned URL lifetime. The client sends only intent and transfer metadata.

The Protocol Buffers definition is the canonical language-independent protocol.
The Dart `TransferAuthorizationProvider` remains transport-independent.

## Operations

| Operation | Idempotency intent |
| --- | --- |
| `InitializeTransfer` | Stable application transfer key or backend idempotency key |
| `PresignParts` | Returns capabilities for explicit part numbers; replay returns equivalent usable capability |
| `ListParts` | Read-only |
| `CompleteTransfer` | Same upload ID and ordered part manifest |
| `AbortTransfer` | Idempotent no-op when already absent |
| `RenewAuthorization` | Replaces only expired opaque capabilities |
| `AuthorizeDownload` | Stable object/version and requested range policy |

## Initialization request

The request contains:

- caller-selected request/intent ID;
- object logical name or opaque application object identifier;
- direction;
- logical plaintext size when known;
- content type, when required;
- requested encryption mode;
- preferred multipart part size and maximum expected part count;
- caller-provided idempotency token;
- requested checksum algorithm, if the backend supports it; and
- optional protocol capability version.

The backend must not trust client-supplied object size to bypass quotas. A server
that can authorize a mutable/unknown length upload applies a stricter configured
limit and records the final committed size after completion.

## Initialization response

The response contains:

- server transfer ID;
- opaque object key/ID and optional version ID;
- `SINGLE_PUT` or `MULTIPART` strategy;
- required HTTP method;
- opaque URL and required signed headers;
- expiration timestamp;
- optional multipart upload ID;
- upload part size/part count constraints;
- initial presigned part capabilities;
- encryption algorithm/context/32-byte key for encrypted transfers; and
- provider warnings/limitations.

URLs, path, query, host, and signed headers must not be parsed and recomposed by
the client.

## Multipart lifecycle

1. The backend creates the multipart upload through the S3 client.
2. The client asks for explicit part-number batches.
3. The backend returns at most its configured batch limit and validates the
   proposed part count and ownership.
4. The client uploads each part directly and records the S3 ETag returned by the
   successful object-storage response.
5. `ListParts` resolves ambiguous upload results without duplicating the object
   or changing the part size.
6. `CompleteTransfer` receives the final ordered `(partNumber, etag)` manifest.
7. `AbortTransfer` is called for explicit cancellation/unrecoverable failure
   according to policy. Backend cleanup also owns abnormal-process recovery.

The backend validates part ordering, count, ownership, size policy, expiry, and
maximum message size.

`CompleteTransfer` is also called after a successful single PUT. In that case
the request has no parts. Completion atomically changes transfer state and
activates an encryption key for downloads. Pending upload keys are never
selected as the current key for an object.

## Renewal

Renewal is requested for an explicit capability ID/operation and does not return
a new logical transfer or upload ID. A single-PUT URL may be renewed before or
during a replayable request. If the original request may have committed, renewal
does not make replay safe by itself; the operation's strategy must determine
that condition.

Upload capabilities cannot be renewed after the transfer is completed. A
transfer-bound download renewal requires a completed object version and reuses
that exact version; otherwise the application must authorize a new download.

The backend may intentionally return `PRECONDITION_FAILED` for expired multipart
state or `PERMISSION_DENIED` for ownership/policy failures. A `403` from the
object-storage request alone is not sufficient evidence to renew.

## gRPC status mapping

| Domain condition | gRPC status |
| --- | --- |
| malformed or out-of-range input | `INVALID_ARGUMENT` |
| missing/invalid credentials | `UNAUTHENTICATED` |
| authenticated but not owner/policy-compliant | `PERMISSION_DENIED` |
| transfer/object state absent | `NOT_FOUND` |
| duplicate idempotency key with a different request | `ALREADY_EXISTS` |
| stale state or invalid transition | `FAILED_PRECONDITION` |
| idempotency/concurrency conflict | `ABORTED` |
| quota/rate limits | `RESOURCE_EXHAUSTED` |
| transient provider/backend failure | `UNAVAILABLE` |
| operation deadline | `DEADLINE_EXCEEDED` |
| unknown internal failure | `INTERNAL` with sanitized details |

gRPC retry is operation-specific. Read-only/list/abort and stable idempotency
operations may be retried by policy; other writes use the same intent key and
require backend deduplication.

## Security

- No file bytes enter RPC messages or streams.
- No presigned URL, key, or authorization token is logged.
- Production requires TLS for gRPC/gRPC-Web and HTTPS for presigned URLs.
- Plaintext gRPC and HTTP are explicit local-test modes.
- Authentication is implemented by an interceptor interface and configured by
  the application backend.
- Error detail must not expose provider credentials, internal endpoints, or
  signed query strings.
- Message, part count, object size, batch count, and expiry limits are explicit.

## Version compatibility

`s3transfer.v1` is extended additively. Existing field numbers and enum values
are never reused. The encryption envelope has its own version and algorithm
identifiers; changing the cryptographic format does not silently mutate the
authorization protocol.
