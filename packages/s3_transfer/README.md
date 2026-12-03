# s3_transfer

Pure Dart support for direct uploads and downloads to S3-compatible storage
using backend-provided presigned URLs.

The package has no Flutter dependency. It provides bounded streaming, direct
and multipart uploads, direct downloads, pause/resume, priority scheduling,
progress, retries, browser Blob sources/destinations, and interoperable
AES-256-GCM encryption.

```dart
final provider = GrpcTransferAuthorizationProvider.native(
  host: 'authorization.example.com',
  port: 443,
);
final client = S3TransferClient(authorizationProvider: provider);

final result = await client
    .upload(
      source: TransferSource.bytes(fileBytes, name: 'example.bin'),
      objectId: 'orders/42/example.bin',
      encryption: TransferEncryptionAlgorithm.aes256Gcm,
    )
    .result;
```

Use `GrpcTransferAuthorizationProvider.web` with a gRPC-Web HTTPS endpoint on
web. A direct presigned request may be supplied to `upload` or `download`
without a provider. Encrypted uploads always require backend authorization.

See the repository [public API](../../docs/public-api.md) and
[backend protocol](../../docs/backend-protocol.md) for contracts and security
boundaries.

## License

Apache License 2.0.
