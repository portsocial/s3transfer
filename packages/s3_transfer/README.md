# s3_transfer

Pure Dart support for direct uploads and downloads to S3-compatible storage
using backend-provided presigned URLs.

The package is designed for Dart CLI/server applications and Flutter, with no
Flutter dependency. It will provide bounded streaming, single and multipart
uploads, in-session lifecycle controls, progress, retries, and interoperable
AES-256-GCM encryption.

Status: `0.1.0` development baseline. Public transfer APIs are being implemented
against the contracts in the repository's `docs/` directory.

See the repository README and `docs/public-api.md` for scope and intended usage.

## License

Apache License 2.0.
