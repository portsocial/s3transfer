@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

void main() {
  test('reads and replays exact browser Blob slices', () async {
    final source = BrowserBlobTransferSource(
      web.Blob(
        <JSAny>[
          Uint8List.fromList(const [1, 2, 3, 4]).toJS,
        ].toJS,
      ),
    );

    final first = await source
        .open(start: 1, length: 2)
        .expand((part) => part)
        .toList();
    final replay = await source
        .open(start: 1, length: 2)
        .expand((part) => part)
        .toList();

    expect(first, [2, 3]);
    expect(replay, first);
  });

  test('commits and exposes a bounded browser Blob', () async {
    final destination = BrowserBlobTransferDestination(maxBytes: 4);
    final sink = await destination.open();
    await sink.add([1, 2]);
    await sink.add([3, 4]);
    await sink.commit();

    final blob = destination.blob as web.Blob;
    final bytes = (await blob.arrayBuffer().toDart).toDart;
    expect(bytes.asUint8List(), [1, 2, 3, 4]);
  });

  test('aborts browser Blob writes above the configured limit', () async {
    final destination = BrowserBlobTransferDestination(maxBytes: 2);
    final sink = await destination.open();

    await expectLater(
      sink.add([1, 2, 3]),
      throwsA(isA<S3TransferCapacityException>()),
    );
    await sink.abort();
    expect(() => destination.blob, throwsStateError);
  });
}
