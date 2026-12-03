# s3_transfer_flutter

Flutter integration for `s3_transfer`.

The plugin adds Flutter file adapters, lifecycle-aware transfer coordination,
Android background transfer support, and iOS background URLSession support.
Applications are not required to use a particular state-management library.

```dart
final source = await XFileTransferSource.create(pickedFile);
final handle = await startBackgroundUpload(
  source: source,
  authorization: presignedPut,
  objectId: 'photos/image.jpg',
);
final result = await handle.result;
```

Native background operations currently support direct presigned PUT and GET
requests. Multipart scheduling and encrypted background staging are deferred
until the app is active. Android uses a foreground data-sync service; iOS uses
a background `URLSession`. See the repository
[background transfer contract](../../docs/background-transfers.md).

## License

Apache License 2.0.
