# S3 Transfer Kit

Production-grade direct file and binary transfers between Dart/Flutter clients
and S3-compatible object storage.

This monorepo contains:

- `packages/s3_transfer`: a pure Dart transfer, retry, multipart, download, and
  encryption library;
- `packages/s3_transfer_flutter`: Flutter/mobile file adapters and native
  Android/iOS background transfer integration;
- `go`: an independently reusable Go authorization, signing, encryption, and
  reference gRPC backend; and
- `proto`: the versioned Protocol Buffers authorization protocol.

The project is under active implementation at version `0.1.0`. See
[project_prompt.md](project_prompt.md) for the complete product specification,
[docs/architecture.md](docs/architecture.md) for module boundaries, and
[PROGRESS.md](PROGRESS.md) for verified implementation state.

No S3 credentials are distributed to clients. File bytes travel directly to and
from object storage using backend-provided presigned capabilities.

## Status

Architecture, authorization contracts, protobuf validation, and the
interoperable encryption-format specification are complete. Package
implementations, integration runners, generated bindings, and release
verification are in progress.

## License

Apache License 2.0. See [LICENSE](LICENSE).
