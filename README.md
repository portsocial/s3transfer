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

The versioned protocol, Go reference backend, Dart transfer core, encryption
format, native/gRPC-Web authorization adapters, browser Blob adapters, and
direct mobile background transfers are implemented. Native gRPC, direct and
multipart provider integration, JavaScript, WebAssembly, and the Android
example build have verification coverage. iOS compilation and physical-device
background behavior require macOS/Xcode and manual device verification.

## Verify

```bash
mise run verify:unit
mise run proto:verify
mise run test:web-js
mise run test:web-wasm
mise run build:android
```

Provider integration tests are opt-in because they start containers:

```bash
mise run test:integration
```

## Reference authorization server

The Go command starts native gRPC and gRPC-Web with the same protobuf service:

```bash
AWS_ACCESS_KEY_ID=... AWS_SECRET_ACCESS_KEY=... \
go run ./go/cmd/s3transfer-server \
  -bucket transfers \
  -endpoint https://s3.example.com \
  -region us-east-1 \
  -tls-cert server.crt \
  -tls-key server.key \
  -web-origin https://app.example.com
```

The command intentionally uses in-memory transfer/key stores and an allow-all
application authorizer. It therefore refuses public listener addresses and may
only bind to loopback; use a trusted reverse proxy for controlled local
demonstrations. Production deployments must provide durable stores and an
identity-aware authorizer without collecting client S3 credentials.

## License

Apache License 2.0. See [LICENSE](LICENSE).
