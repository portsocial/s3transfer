# Project progress

## S3 Transfer Kit implementation

- [x] Recovered the prior session state. No product implementation had started; the specification in `project_prompt.md` is the source of truth.
- [x] Approved a dependency-ordered 35-task implementation plan covering architecture, contracts, Go, Dart, browser/WASM, Flutter/mobile, hardening, CI, documentation, and release evidence.
- [x] Verified the pinned toolchain: Flutter 3.50.1 with Dart 3.14.0, Go 1.27.4, Buf 1.75.0, Java 21, and Docker 29.10.1.
- [x] Verified `flutter doctor -v`: no issues; Android SDK 36, accepted Android licenses, Chrome 158, and Linux desktop support are available.
- [x] Verified the desired `s3_transfer` and `s3_transfer_flutter` package names currently return 404 from pub.dev and appear available. No package was published or reserved.
- [x] Validated current official platform and dependency documentation. The resulting capability constraints and verification spikes are recorded in `docs/feasibility.md`.
- [x] Implemented and reviewed the architecture/contracts foundation. Public Dart, backend authorization, lifecycle, progress, retry, and the versioned AES-256-GCM envelope are documented in `docs/`, with canonical interoperability vectors.
- [x] Implemented and verified the Go reference backend and S3 provider integration harness. The reusable Go module compiles, and digest-pinned RustFS and LocalStack containers start, report ready, and terminate through Testcontainers tests.
- [x] Implemented the Go signing/coordinator slice with AWS SDK v2, secure custom endpoints, direct PUT/GET presigning, bounded multipart coordination, provider-observed completion validation, durable-store interfaces, completion recovery, and idempotent abort.
- [x] Verified real Go signing flows against both RustFS and LocalStack, including empty and 50 KiB direct uploads, 5 MiB plus one multipart upload, downloads, listing, completion, and abort cleanup.
- [x] Implemented and reviewed the Go AES-256-GCM envelope with bounded streaming, strict versioned parsing, known/unknown length finalization, authenticated framing, checked uint64 sizing, staged-ciphertext retry policy, and five byte-for-byte canonical vectors.
- [x] Implemented the Go reference gRPC and gRPC-Web authorization server with TLS/default-secure transport, exact origin policy, target-specific authorization, versioned/transfer-scoped key activation, size-bounded multipart coordination, durable lifecycle interfaces, and native gRPC verification.
- [x] Completed the Go backend checkpoint with real gRPC authorization plus encrypted 50 KiB single PUT and 32 MiB multipart transfers, list/complete/download/decrypt, on both RustFS and LocalStack.
- [x] Hardened backend lifecycle state so completion and abort claim disjoint atomic transitions, idempotency verifies existing ownership, and pending keys cannot shadow committed object versions.
- [x] Replaced the pure Dart scaffold with public transfer/error/progress/result types plus replayable and one-shot sources, backpressured memory destinations, and lifecycle handle contracts; package analysis and focused tests pass.
- [x] Added the pure Dart presigned HTTP transport with opaque URL/header preservation, HTTPS/loopback policy, no redirects, timeout/body abort, caller cancellation, range length validation, exact streamed byte accounting, and sanitized failures. Native-server tests pass.
- [x] Implemented direct single PUT and GET client handles with state/progress/results, destination commit/abort, content-length integrity, typed source/destination errors, cancellation linearization, and active-handle cleanup on client close.
- [x] Implemented provider-backed multipart orchestration with exact presign batch validation, S3-valid 5 MiB+ parts, global transfer/request/buffer limits, concurrent ranged uploads, ETag manifests, aggregate progress, cancellation-aware completion, and abort cleanup tests.
- [x] Added priority/aging transfer admission, replay-safe retry/backoff and HTTP-date Retry-After handling, global provider/HTTP request permits through response bodies, pause/resume token resets, and atomic cancellation/completion/cleanup terminal state.
- [x] Implemented the Dart AES-256-GCM V1 envelope with canonical Go/Node byte equality, streaming decrypt/authentication checks, BigInt uint64 sizing, pre-sized bounded ciphertext staging, zero-copy part replay, fail-closed upload intent, and encrypted single/multipart/download client tests.
- [x] Added provider-authorized downloads and the generated-protobuf gRPC adapter. Native and gRPC-Web connection factories are platform-selected, all control RPCs are mapped, malformed responses and conflicting encryption fail closed, gRPC diagnostics are sanitized, and the public package compiles to JavaScript and WebAssembly.
- [x] Added platform-selected browser Blob upload and bounded download adapters with replayable slicing, streaming reads, cancellation cleanup, explicit 64 MiB defaults, and capacity errors; real Chrome tests pass under both dart2js and dart2wasm.
- [x] Added Flutter `XFile` replayable/ranged upload sources and atomic native temporary-file download destinations, with abort cleanup and focused Flutter tests.
- [x] Added direct presigned native background transfers with generated Pigeon bindings, polling/cancellation/result handles, Android foreground data-sync service progress and cleanup, and iOS background URLSession upload/download delegation. Dart tests and the Android example build pass; iOS compilation requires macOS/Xcode and is documented as an environment-limited verification gap.
- [x] Verified an actual Dart VM gRPC client against the Go reference service over loopback, including generated protobuf upload and download authorization mapping, deadlines, and channel cleanup.
- [x] Built the Flutter example for actual JavaScript and WebAssembly execution, served it with required cross-origin isolation/MIME headers, confirmed runtime indicators in Chrome, and verified real gRPC-Web download authorization against the Go reference service in both compilers.
- [x] Completed a focused adversarial security review. The allow-all Go reference command was constrained to loopback-only listeners with address-policy tests so it cannot expose unauthenticated presigning through public native or gRPC-Web listeners.
- [x] Added a canonical deterministic integration fixture manifest and a streaming Go fixture generator covering empty, 50 KiB, 5 MiB, boundary-plus-one, and 32 MiB files with verified SHA-256 values.
- [x] Added and adversarially reviewed transport-independent Go protocol validation for opaque signed requests, HTTPS/loopback policy, header credential injection, encryption authorization expiry, limits, and multipart manifests.
- [x] Established reproducible Buf generation for Go and Dart, pinned generation plugins, and shared `mise` format/analyze/test verification tasks. Generated bindings compile on both runtimes.
- [x] Implemented and verified the pure Dart transfer core and encryption interoperability. The pure Dart and Flutter plugin packages resolve, analyze, and pass their full tests.
- [x] Implemented and verified JavaScript and WebAssembly browser execution, including real Chrome Blob tests, Flutter runtime selection, and gRPC-Web authorization.
- [x] Implemented Flutter adapters plus Android/iOS background transfer support. Android builds and control tests pass; iOS is statically implemented and requires macOS/Xcode plus physical-device lifecycle verification.
- [x] Completed reliability, performance, security, documentation, CI, and release-readiness verification.

## Final verification

- Formatting, Buf lint/generation, Pigeon generation, Dart/Flutter analysis,
  unit tests, Go tests, Chrome dart2js/dart2wasm tests, Flutter JS/WASM builds,
  and the Android APK build pass.
- The opt-in Testcontainers suite passes against digest-pinned RustFS and
  LocalStack, including 32 MiB encrypted multipart integration.
- Package publication dry runs pass with no package warnings. The Flutter
  package reports its intentional local `s3_transfer` dependency override as a
  hint.
- The security review's single high-severity finding was fixed and covered by
  loopback-address policy tests.
- The only unexecuted platform gate is iOS/macOS compilation and physical-device
  background lifecycle testing, which this Linux environment cannot provide.

## Shared coding-agent skills

- [x] Identified the project’s existing `.agents/skills` directory and `skills-lock.json`. The working tree already had a change to `mise.toml`.
- [x] Installed the eight pinned upstream skills into a temporary staging checkout using Skills CLI 1.10.0. All staged files match the reviewed snapshots byte for byte, and the 25 existing lock entries are intact.
- [x] Validated the staged local mise skill and matched the four upstream license texts to their source commits.
- [x] Copied the eight pinned upstream skills and four upstream license texts into `.agents/`.
- [x] Added the validated project-local mise skill based on the official CLI and trust documentation.
- [x] Recorded the eight upstream commit pins in `skills-lock.json` and added relative directory links for Claude Code, Continue, Roo Code, and Windsurf.
- [x] Verified the installed files match staging byte for byte, the links resolve to the shared directory, the 25 existing lock entries are intact, and the prior `mise.toml` edit is preserved.
- [x] Confirmed Skills CLI 1.10.0 lists all nine new skills at project scope. The eight upstream skills are tracked by the CLI lockfile. The repository owns the mise skill directly.

The shared directory holds the authoritative skill files. Claude Code, Continue, Roo Code, and Windsurf discovery paths refer to those files. `AGENTS.md` points agents to the shared files for direct reading when they use another discovery convention. Upstream license texts are stored alongside the skills, and the pinned bundles are byte-for-byte identical to their source commits.

The mise skill passed frontmatter validation, and `git diff --check` passed. Verification covered files and discovery paths. Individual agent sessions did not run the skills. No installation work remains.

## GitHub Actions version update

- [x] Inventoried both workflows and checked the latest stable upstream releases and their migration notes. Both workflows use hosted Ubuntu runners and provide no action inputs.
- [x] Set Checkout to `v7.0.1`, mise-action to `v5.5.0`, and setup-chrome to `v2.2.0` wherever used. The former Chrome `v2` tag resolves to the same commit.
- [x] Verified all 11 action references against the expected versions and confirmed the workflow diffs contain only version changes. `actionlint` v1.7.12 and `git diff --check` passed. Hosted workflow runs have not been verified.

## CI fixes from local `act` runs

- [x] Reproduced the workflow failures with `act` 0.2.99. The shared unit task needed Dart dependencies, the browser runner needed Chrome libraries and a root-container launch option, and the Android runner needed an SDK. Setting the Testcontainers host to loopback passed both provider suites on the Linux host network.
- [x] Added `dart pub get` to the shared Dart analysis task so verification also works in a clean checkout.
- [x] Configured CI to install Chrome libraries, use the action's Chrome executable, and select the sandbox preset only in root `act` jobs. Added pinned Android SDK setup and documented Linux `act` commands and cache options.
- [x] `actionlint`, `git diff --check`, and the documented host-networked `act` integration job passed. The integration run exercised both RustFS and LocalStack.
- [x] The isolated browser job passed both Chrome test suites and both Flutter web builds.
- [x] The isolated Android job installed the pinned SDK packages and built `app-debug.apk`.
- [x] The isolated `verify` job passed, including generated-code checks. The release dry run exposed a cold Go build timeout in the Dart gRPC test. Shared verification now runs the Go suite before the Dart suite to warm the fixture's dependencies.
- [x] The `publish` retry passed the native gRPC test with empty Go caches, then completed both publication dry runs.
- [x] The final `verify` rerun passed formatting, analysis, unit tests, protobuf generation verification, and Pigeon verification with empty Go caches. All four CI jobs and the release dry run passed under `act` on Linux.

## Hosted Chrome sandbox

- [x] Traced the GitHub-hosted Chrome startup failure to the Chrome for Testing binary running outside Ubuntu's packaged Chrome sandbox policy.
- [x] Selected the runner's packaged Chrome on GitHub and kept the pinned Chrome setup action for local `act` runs.
- [x] Verified the workflow with `actionlint` and `git diff --check`.
- [x] The local `act` browser job passed both Dart browser suites and both Flutter web builds with the existing Chrome setup and root preset.
- [x] GitHub Actions run 47159340779 skipped the Chrome setup action and passed both browser test suites and both Flutter web builds.

## Local `act` mise task

- [x] Added `mise run ci:act` and documented it alongside the manual commands. The task runs all five jobs, reports failure if any job fails, and cleans up its temporary action cache.
- [x] `mise tasks validate` passed. A stub confirmed all five invocations, their Docker options, continued execution after a failed job, and cache cleanup on success, failure, and Ctrl-C.
- [x] `mise run ci:act` exited successfully after all five jobs passed in an isolated Linux Docker checkout with a prewarmed mise tool cache.

## Dart single PUT completion

- [x] Confirmed that the Dart client reports an encrypted single PUT as complete without calling the required gRPC completion operation. A download then receives ciphertext without decryption metadata.
- [x] Added the Dart-to-Go round-trip regression test and observed it fail because the destination received ciphertext.
- [x] Added the optional single-PUT completion callback. The encrypted Dart-to-Go round trip passes after the client awaits completion.
- [x] Verified 68 Dart VM tests, Dart analysis, Chrome tests compiled to JavaScript and Wasm, Go tests and vet, and encrypted gRPC round trips against RustFS and LocalStack.

## Go store deployment guidance

- [x] Documented shared storage requirements on the three store interfaces and process-local state loss on their in-memory implementations.
- [x] Verified the comment-only change with `gofmt`, `go test ./...`, `go vet ./...`, and `git diff --check`.

## Go linting

- [x] Pinned golangci-lint 2.15.0 in mise and added the standard linters to `verify:unit`, which CI already runs.
- [x] Updated five Go integration-test HTTP response-body closes to report errors, as required by `errcheck`.
- [x] `golangci-lint config verify`, `mise tasks validate`, and `mise run lint:go` passed. The full lint run reported zero issues.
- [x] Go unit tests and the opt-in provider integration suites for `go/integration`, `go/server`, and `go/signing` passed. The modified Go files pass `gofmt` and `git diff --check`.
