# S3 Transfer Encryption Format V1

Status: proposed for V1 implementation

## Scope

This document specifies the binary encrypted-object format shared by the Go and
Dart implementations. It is independent of transport, gRPC, Flutter, and S3
multipart boundaries.

The format uses AES-256-GCM from maintained cryptographic libraries. It does not
define a new primitive. This design has not been independently audited.

## Security goals

- Encrypt file bytes with AES-256-GCM.
- Use a fresh 96-bit nonce for every independently authenticated chunk.
- Authenticate the container header, chunk order, chunk length, finalization, and
  encrypted-stream context.
- Detect corruption, removal, duplication, reordering, insertion, appending, and
  truncation before a transfer is reported complete.
- Stream encryption and decryption with bounded memory.
- Support known and unknown plaintext lengths without weakening truncation
  detection.
- Recreate identical ciphertext for a multipart part retry when given the same
  stream header and plaintext range.

## Inputs

| Name | Representation | Requirement |
| --- | --- | --- |
| Data key | 32 bytes | Cryptographically random, unique per encrypted object |
| Nonce prefix | 4 bytes | Cryptographically random and stored in the header |
| Context ID | 16 bytes | Immutable identifier supplied or generated with authorization |
| Plaintext chunk size | 32-bit unsigned integer | 1..1,048,576 bytes; V1 default 65,536 |
| Plaintext length | 64-bit unsigned integer | Exact length, or unknown sentinel |

Key scope and ciphertext scope must be one-to-one. Reusing a 256-bit key for a
second stream violates V1's security precondition even if the nonce prefix is
different.

## Byte order

All integer fields are unsigned and big-endian. There is no padding between
fields. The integer values are serialized exactly as shown below.

Bit fields reserve the value zero for absence. Unknown header or frame flag bits
are rejected.

## Container layout

```text
+------------------------ 64 bytes ------------------------+
| fixed encrypted-stream header                             |
+-------------------- N encrypted frames -------------------+
| frame header | ciphertext | 16-byte authentication tag    |
+-----------------------------------------------------------+
```

An encrypted stream always contains at least one frame. An empty plaintext
produces one final frame with zero-length ciphertext.

## Fixed header

The fixed header is exactly 64 bytes:

```text
offset  width  field
0       8      magic
8       2      format version
10      2      algorithm identifier
12      4      flags
16      4      header length
20      4      plaintext chunk size
24      4      reserved
28      8      plaintext length
36      4      nonce prefix
40      4      reserved
44      16     context ID
60      4      reserved
```

### Field definitions

- **magic**: bytes `53 33 54 4B 45 4E 43 01` (`"S3TKENC"` plus `01`).
- **format version**: `0x0001`.
- **algorithm identifier**: `0x0001`, meaning AES-256-GCM with a 12-byte nonce
  and 16-byte tag.
- **flags**:
  - bit 0 (`KNOWN_LENGTH`): plaintext length is known;
  - all other bits: reserved and must be zero.
- **header length**: `64`.
- **plaintext chunk size**: configured chunk length for all non-final frames.
- **reserved**: all bytes zero.
- **plaintext length**:
  - exact plaintext length when `KNOWN_LENGTH` is set;
  - `0xffffffffffffffff` otherwise.
- **nonce prefix**: four random bytes. The prefix is not the uniqueness
  mechanism by itself; the per-key chunk index is the unique nonce component.
- **context ID**: sixteen immutable bytes supplied by the backend or a local
  caller. The decryption caller must compare it with the expected context before
  releasing plaintext.

The complete 64-byte header is authenticated as associated data by every frame.

## Frame layout

Every frame has a 24-byte fixed prefix:

```text
offset  width  field
0       8      chunk index
8       4      plaintext length
12      4      ciphertext length
16      2      flags
18      2      reserved
20      4      reserved
```

The serialized frame is:

```text
frameHeader || ciphertext || authenticationTag
```

`authenticationTag` is always 16 bytes.

### Field definitions

- **chunk index**: zero-based sequence number, encoded as 64-bit unsigned.
- **plaintext length**: number of plaintext bytes in this frame.
- **ciphertext length**: must equal `plaintext length` for AES-GCM in V1.
- **frame flags**:
  - bit 0 (`FINAL`): this is the final frame;
  - all other bits: reserved and must be zero.
- **reserved**: all bytes zero.

The complete 24-byte frame prefix is associated data for the frame's AES-GCM
operation. It is not authenticated as ciphertext.

## Nonce derivation

For chunk index `i`, the 96-bit AES-GCM nonce is:

```text
noncePrefix || bigEndian64(i)
```

The prefix is 4 bytes from the header. The chunk index is an 8-byte unsigned
big-endian integer.

Under one data key:

- every chunk index is used exactly once;
- each chunk index corresponds to exactly one frame;
- the parser rejects an index other than the next expected index; and
- at most `2^64 - 1` frames may be produced, with `2^64 - 2` as the final valid
  index.

Index `2^64 - 1` is reserved so incrementing the expected index cannot wrap
before the next frame is rejected. V1 supports known plaintext lengths through
`2^64 - 2`; `2^64 - 1` is the unknown-length sentinel. Implementations may
configure stricter provider or platform limits but must reject them before
unsafe integer conversion or allocation.

## Associated data

For frame `i`, associated data is exactly:

```text
serializedHeader || serializedFrameHeader
```

The encryption library receives this value as AAD and the frame's plaintext as
input. The 128-bit returned tag is stored after the ciphertext.

Because the header is included in every AAD:

- changing the version, algorithm, flags, chunk size, declared length, nonce
  prefix, or context ID invalidates every frame; and
- changing a frame's order/index, length, ciphertext-length field, or final flag
  invalidates that frame.

## Encryption algorithm

1. Validate the key, chunk size, context ID, and declared-length policy.
2. Generate the nonce prefix using the operating system cryptographic random
   number generator or approved Web Crypto equivalent.
3. Serialize the 64-byte header.
4. Read plaintext chunks in order.
5. For every chunk, serialize its frame header with the `FINAL` flag when the
   producer knows this is the last plaintext chunk.
6. Encrypt and authenticate the chunk with AES-256-GCM, the key, the derived
   nonce, and the header/frame-header AAD.
7. Emit `frameHeader || ciphertext || 16-byteTag`.
8. Emit exactly one final frame.
9. Release mutable key/chunk references promptly after all output is complete.

Production encryption never accepts a caller-supplied nonce prefix. It accepts a
caller-supplied prefix only through an internal test-vector API that is not part
of the normal public transfer surface.

## Known-length streams

When `KNOWN_LENGTH` is set:

- plaintext length is the exact advertised logical length;
- every non-final frame is exactly `plaintext chunk size`;
- the sum of plaintext lengths must equal the header length;
- `FINAL` is set on the frame that brings the sum to the exact length;
- no bytes may follow the final frame;
- if length is zero, the only frame has zero plaintext/ciphertext length and
  `FINAL`; and
- EOF before the sum is reached is an authentication/truncation failure.

For a known plaintext length `L` and chunk size `C`:

```text
frameCount(L) = max(1, ceil(L / C))
encryptedSize(L) = 64 + L + frameCount(L) * (24 + 16)
```

The encryption function must reject a computed size that does not fit the
configured API's safe integer range. It must never coerce an unsafe 64-bit
length to a JavaScript double.

## Unknown-length streams

When `KNOWN_LENGTH` is absent, the header uses
`0xffffffffffffffff` as the length sentinel. The producer may learn the final
chunk only at end-of-stream.

Rules:

- all complete frames before the final frame have exactly `plaintext chunk
  size`;
- the producer may hold one plaintext chunk while determining EOF;
- the final frame can be zero through `plaintext chunk size` bytes;
- when EOF is observed immediately after a complete chunk, that complete chunk
  is canonicalized with `FINAL`; an additional zero-length final frame is valid
  input but is not emitted by the reference encoders;
- the final frame is mandatory even when the stream ended on a chunk boundary;
- EOF with no final frame is a truncation failure; and
- bytes after the final frame are an append failure.

Unknown length therefore uses authenticated final framing, not unprotected
implicit EOF.

## Decryption

1. Read and validate the exact 64-byte header.
2. Reject unsupported versions/algorithms, unknown flags, wrong header length,
   zero or oversized chunk size, invalid length sentinel combinations, and
   unexpected context.
3. For chunk index `0..`:
   - read exactly 24 frame-header bytes;
   - require the next expected index;
   - validate lengths, flags, reserved bytes, and known-length consistency;
   - enforce the configured maximum output and frame count;
   - read exactly `ciphertext length` plus 16 tag bytes;
   - authenticate/decrypt with the header plus frame header as AAD; and
   - append or emit plaintext only after that frame authenticates.
4. After `FINAL`, require logical EOF. Any trailing byte is an error.
5. For known lengths, require exact logical totals and no premature final.

Authentication failure never exposes unauthenticated plaintext from the failed
frame. A previously emitted frame has authenticated successfully, but callers
must treat the complete object as failed and remove/roll back any partial
destination when integrity is required.

## Multipart retry behavior

Encryption chunks are independent of S3 multipart parts. A reproducible
multipart retry stages and replays the already encrypted bounded ciphertext
range. It must not re-encrypt plaintext while reusing a header, key, nonce
prefix, or frame index. A new encryption operation always uses a fresh stream
header and nonce prefix.

The transfer layer may discard staged ciphertext only after the corresponding
part is durably committed or the complete transfer is terminal. A source that
cannot be replayed must be staged before encryption rather than weakening nonce
uniqueness.

## Limits

- Key size: 32 bytes exactly.
- Nonce: 12 bytes exactly.
- Tag: 16 bytes exactly.
- Frame count: at most `2^64 - 1`, with final valid index `2^64 - 2`.
- Plaintext chunk size: 1..1,048,576 bytes.
- Context ID: 16 bytes exactly.
- Known plaintext length: `0` through `2^64 - 2` bytes, subject to stricter
  caller/provider limits.
- V1 implementation defaults: 65,536-byte encryption chunks.
- One key authorizes one stream. Silent key rotation inside a container is not
  allowed.

## Error classes

Parsers distinguish, without exposing key or ciphertext contents:

- unsupported version or algorithm;
- invalid header or reserved bits;
- invalid context;
- invalid chunk size/count/length;
- unsafe integer overflow;
- unexpected chunk index;
- malformed final framing;
- authentication failure;
- truncation;
- trailing data;
- key misuse; and
- output/transport limit exceeded.

Authentication failure messages must not reveal whether corruption occurred in
ciphertext, tag, or AAD. That distinction is intentionally not a public oracle.

## Version compatibility

V1 parsers:

- reject a version greater than `1`;
- reject unknown algorithms;
- reject unknown flag bits;
- do not attempt heuristic parsing or downgrade; and
- reserve new major format semantics for a new format-version value.

Changing the protobuf or S3 multipart version does not change this format.

## Deterministic interoperability vectors

Canonical vectors are stored in
`integration/fixtures/encryption/v1-vectors.json`. Each vector contains:

- fixed 32-byte key;
- fixed 4-byte nonce prefix;
- fixed 16-byte context ID;
- exact chunk size;
- plaintext bytes and SHA-256;
- complete ciphertext container bytes and SHA-256; and
- invalid variants for each security-sensitive parser rule.

Production code must use an OS CSPRNG for keys and nonce prefixes. The fixed test
values are cryptographic test material, not credentials, and must be unreachable
from the production transfer API. Both implementations must reproduce the
container bytes and SHA-256 values exactly.

Required vector cases:

1. empty input, known length;
2. one byte;
3. exactly one encryption chunk;
4. one chunk plus one byte;
5. several chunks, including a final zero-length unknown-length frame;
6. multi-byte binary input containing `0x00` and `0xff`;
7. changed header byte;
8. changed frame index;
9. truncated ciphertext/tag;
10. changed final bit;
11. removed middle frame;
12. duplicated middle frame;
13. reordered frames;
14. bytes appended after final;
15. wrong expected context; and
16. 64-bit encrypted-size boundary arithmetic rejection.

## Threat model and limitations

The format protects confidentiality and integrity only while the data key is
not exposed. It does not protect filenames, approximate sizes, transfer timing,
S3 metadata, or access to presigned capabilities. Object storage can deny
service, delete ciphertext, or retain copies.

Garbage-collected Dart runtimes cannot guarantee memory zeroization. Mutable key
and chunk buffers are overwritten/cleared where practical and retained no
longer than needed; immutable copies are not silently treated as securely
erased.

The application backend controls key authorization, distribution, storage, and
retention. Leaked data keys and presigned URLs remain a deployment security
event.
