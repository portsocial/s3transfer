import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';

void main() {
  test('memory destination fails closed at its configured limit', () async {
    final destination = TransferDestination.memory(maxBytes: 2);
    final sink = await destination.open();

    await expectLater(
      sink.add([1, 2, 3]),
      throwsA(isA<S3TransferCapacityException>()),
    );
    await sink.abort();

    expect(destination.bytes, isEmpty);
    expect(destination.isCommitted, isFalse);
  });
}
