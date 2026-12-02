# Platform Feasibility

This record captures the current platform review performed before the S3 Transfer
Kit V1 contracts were frozen. Tool versions are pinned in `mise.toml`:
Flutter 3.50.1, Dart 3.14.0, Go 1.27.4, and Buf 1.75.0.

## Verified capabilities

| Area | Verified capability | V1 constraint and decision |
| --- | --- | --- |
| Dart native I/O | `dart:io` supports streaming byte reads/writes and `HttpClient`; a pure Dart package can remain independent of Flutter. | Keep platform-neutral interfaces in `s3_transfer`; put file and networking implementations behind replaceable adapters. |
| Flutter Web JS/WASM | `flutter build web --wasm` emits a dual-target bundle. `bool.fromEnvironment('dart.tool.dart2wasm')` identifies an actual Wasm runtime. | JS and WASM are separate test targets. A successful build does not prove Wasm execution. |
| Browser HTTP | `package:http` is the portable Dart HTTP boundary and `package:web` is the supported browser interop layer. Browser upload progress is not equivalent to native incremental streaming progress. | Report library-known chunk progress; do not misrepresent XHR/fetch internals as byte-upload acknowledgement. Browser behavior requires an actual Chrome test. |
| Native gRPC | `package:grpc` supports native Dart channels, TLS, call metadata, deadlines, and cancellation. | Production native channels use TLS. Plaintext is an explicit local-test option only. |
| Browser gRPC-Web | `package:grpc/grpc_web.dart` supports gRPC-Web-capable servers. Native HTTP/2 gRPC is not directly exposed by ordinary browser networking. | The Go reference server exposes a gRPC-Web wrapper or requires a separately documented proxy-compatible endpoint. JS and WASM integration tests exercise the browser channel. |
| S3 presigning | AWS SDK for Go v2 provides `s3.NewPresignClient` operations for `PutObject`, `GetObject`, and multipart part uploads, and the normal `s3.Client` operations for multipart lifecycle control. | Resolve custom S3 endpoints through an explicit configuration and enable path-style addressing for compatibility-test providers. Clients never receive S3 credentials. |
| Buf generation | Buf v2 generation supports pinned remote plugins and clean generation. Go messages and gRPC stubs require separate `protoc-gen-go` and gRPC-Go plugins. | Pin every plugin version. Generate into committed trees, then verify regeneration produces no diff. Use a local/pinned Dart plugin if a suitable maintained remote plugin is not available. |
| AES-256-GCM | Go's standard `crypto/cipher` exposes authenticated GCM encryption. Dart's `package:cryptography` is cross-platform, and Pointy Castle is another pure-Dart AES/GCM option. | Use 64 KiB-class chunk framing and one fresh random nonce per chunk. Authenticate metadata and sequence numbers through the AAD. Treat the cryptographic output as a versioned binary format shared by Go and Dart; never buffer a complete file. |
| Testcontainers for Go | Generic-container APIs support mapped ports, wait strategies, and cleanup hooks in the test lifecycle. | Each test suite owns and destroys its container state. Readiness is explicit, and cleanup runs even when the test fails. |
| LocalStack | LocalStack exposes S3 at its local edge endpoint. Test credentials and path-style access are appropriate for isolated tests. | Use a disposable current LocalStack image, test-only credentials, and loopback-only host binding. |
| RustFS | RustFS publishes a container image and S3-compatible endpoint with explicit access-key/secret-key configuration. | Require explicit readiness and isolated data volumes. Do not use browser integration until CORS is configured and tested. |
| Android background transfer | Android enforces background execution and network constraints. Work requiring foreground-like lifetime needs the platform's foreground worker/service model. | Keep OS work bounded and cancellable. The package reports capabilities and limitations; it does not guarantee force-close or reboot persistence. |
| iOS background transfer | `URLSession` upload/download tasks support background sessions and delegate delivery outside a normal foreground request. | Upload tasks require a staged file URL. The app/plugin retains the background-session identifier and handles delegate callbacks, while V1 still excludes guaranteed force-close/reboot restoration. |

## Required implementation spikes

The following capabilities are intentionally not accepted on documentation alone:

1. exact Dart gRPC and protobuf plugin versions reproducible through Buf;
2. `package:http`/browser behavior with presigned PUT request bodies under JS and
   WASM, including CORS and progress;
3. selected Dart AES-GCM dependency behavior in native, JS, and WASM;
4. RustFS multipart/ETag and presigned URL behavior;
5. LocalStack presigned URL and multipart compatibility with the Go SDK;
6. Android background multipart part scheduling under current system limits; and
7. iOS background upload callback behavior and secure staging cleanup.

## Primary official sources

- Dart platforms: <https://dart.dev/overview#platform>
- Dart HTTP package: <https://pub.dev/documentation/http/latest/>
- Dart browser interop: <https://pub.dev/documentation/web/latest/>
- Flutter Wasm: <https://docs.flutter.dev/platform-integration/web/wasm>
- gRPC Dart: <https://github.com/grpc/grpc-dart>
- gRPC-Web: <https://github.com/grpc/grpc-web>
- AWS SDK for Go v2 S3: <https://pkg.go.dev/github.com/aws/aws-sdk-go-v2/service/s3>
- AWS SDK Go v2 presigner: <https://pkg.go.dev/github.com/aws/aws-sdk-go-v2/service/s3#PresignClient>
- Buf generation: <https://buf.build/docs/generate/>
- LocalStack installation: <https://docs.localstack.cloud/aws/getting-started/installation/>
- LocalStack test integrations: <https://docs.localstack.cloud/aws/customization/integrations/testing/testcontainers/>
- RustFS: <https://docs.rustfs.com/>
- Android background work: <https://developer.android.com/develop/background-work/background-tasks>
- Android WorkManager: <https://developer.android.com/develop/background-work/background-tasks/persistent>
- Apple URLSession background tasks: <https://developer.apple.com/documentation/foundation/url_loading_system/downloading_files_in_the_background>

## Decisions

- Use established cryptography and HTTP libraries; do not implement cryptographic
  primitives, SigV4, or provider-specific signing on clients.
- Define the protocol and envelope before any transfer orchestrator.
- Require executable browser and mobile smoke tests for claimed platform support.
- Document a capability/verification matrix rather than presenting a platform
  implementation as production-verified when the required runtime was unavailable.
