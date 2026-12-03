# Native background transfers

## Supported capability

`s3_transfer_flutter` starts direct presigned PUT and GET operations in native
code. The app may be minimized, locked, or suspended while the task is active.
The current implementation does not persist transfer restoration across process
termination or device restart.

Android uses a foreground data-sync service and user-visible notification.
Android 13+ requires the host app to request notification permission before
starting a background task. iOS uses a file-backed background `URLSession`.
Transfers remain subject to operating-system power, networking, and quota
policies.

## Lifecycle and integrity

Native progress, cancellation, HTTP status, transfer length, ETag, and final
file commit are reported through Pigeon snapshots. Downloads are staged beside
the destination and renamed only after the HTTP and byte-length checks pass.
Failures and cancellation remove the temporary download.

The Dart background handle polls native state and resolves success only after
the native operation reports completion. A provider-generated URL must be an
absolute HTTPS URL; redirects, credentials in the URL, unsafe headers, and
encrypted direct PUTs are rejected.

## Current boundaries

- Multipart uploads are coordinated by `S3TransferClient` while Dart is active.
- Encrypted upload/download staging and finalization are not delegated to the
  operating system.
- Authorization renewal during a suspended task is not implemented. Callers
  should provide URLs with enough lifetime for the native work.
- Native transfer state is process-local rather than durable resume state.
- Android APK builds and Dart control tests are automated. iOS compilation needs
  macOS/Xcode, and both platforms require physical-device lifecycle checks.

## Verification

```bash
cd packages/s3_transfer_flutter
flutter test
cd example
flutter build apk --debug
```

Manual mobile checks should lock the screen, switch networks, minimize the app,
cancel active work, verify progress, and confirm that the destination is absent
until a successful completion.
