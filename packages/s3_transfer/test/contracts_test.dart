import 'dart:typed_data';

import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';

void main() {
  group('TransferSource', () {
    test('bytes are replayable and support bounded ranges', () async {
      final source = TransferSource.bytes(Uint8List.fromList([0, 1, 2, 3]));

      expect(source.length, 4);
      expect(source.isReplayable, isTrue);
      expect(await source.open(start: 1, length: 2).toBytes(), [1, 2]);
      expect(await source.open().toBytes(), [0, 1, 2, 3]);
    });

    test('bytes copy caller-owned mutable data', () async {
      final input = Uint8List.fromList([1, 2]);
      final source = TransferSource.bytes(input);

      input[0] = 9;

      expect(await source.open().toBytes(), [1, 2]);
    });

    test('one-shot streams cannot be opened twice', () async {
      final source = TransferSource.stream(
        Stream<List<int>>.fromIterable([
          [1],
          [2],
        ]),
        length: 2,
      );

      expect(await source.open().toBytes(), [1, 2]);
      expect(() => source.open(), throwsA(isA<StateError>()));
    });

    test('invalid ranges fail before opening the source', () {
      final source = TransferSource.bytes(Uint8List(4));

      expect(() => source.open(start: -1), throwsA(isA<RangeError>()));
      expect(() => source.open(start: 5), throwsA(isA<RangeError>()));
      expect(() => source.open(length: 5), throwsA(isA<RangeError>()));
    });
  });

  group('TransferDestination', () {
    test('memory destination commits exact bytes', () async {
      final destination = TransferDestination.memory();
      final sink = await destination.open();

      await sink.add([1, 2]);
      await sink.add([3]);
      await sink.commit();

      expect(destination.bytes, [1, 2, 3]);
      expect(destination.isCommitted, isTrue);
    });

    test('aborted memory destination discards bytes', () async {
      final destination = TransferDestination.memory();
      final sink = await destination.open();
      await sink.add([1, 2]);

      await sink.abort();

      expect(destination.isCommitted, isFalse);
      expect(destination.bytes, isEmpty);
    });
  });

  group('Transfer models', () {
    test('progress reports committed fraction without retry inflation', () {
      final progress = TransferProgress(
        processedBytes: 10,
        networkBytes: 14,
        committedBytes: 5,
        totalBytes: 10,
        currentBytesPerSecond: 2,
        smoothedBytesPerSecond: 3,
        retryCount: 2,
      );

      expect(progress.fraction, 0.5);
      expect(progress.percent, 50);
      expect(progress.isIndeterminate, isFalse);
      expect(progress.networkBytes, greaterThan(progress.processedBytes));
    });

    test('unknown progress is indeterminate', () {
      const progress = TransferProgress(committedBytes: 4, networkBytes: 4);

      expect(progress.isIndeterminate, isTrue);
      expect(progress.fraction, isNull);
      expect(progress.percent, isNull);
    });

    test('exception strings redact causes and sensitive values', () {
      final error = S3TransferAuthorizationException(
        'presigned capability expired',
        cause: StateError(
          'https://storage.example/object?X-Amz-Signature=secret',
        ),
      );

      expect(error.toString(), contains('presigned capability expired'));
      expect(error.toString(), isNot(contains('X-Amz-Signature')));
      expect(error.code, 'authorization_error');
    });
  });
}

extension on Stream<List<int>> {
  Future<List<int>> toBytes() async {
    final bytes = <int>[];
    await for (final chunk in this) {
      bytes.addAll(chunk);
    }
    return bytes;
  }
}
