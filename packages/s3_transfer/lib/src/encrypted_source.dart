import 'dart:typed_data';

import 'encryption.dart';
import 'source.dart';

final class EncryptedTransferSource extends TransferSource {
  EncryptedTransferSource._(this._encrypted, this._name, this._contentType);

  static Future<EncryptedTransferSource> stage(
    TransferSource source,
    EncryptionOptions options, {
    required int maximumBytes,
  }) async {
    if (!source.isReplayable) {
      throw ArgumentError('encrypted transfer source must be replayable');
    }
    final plaintextLength = source.length;
    if (plaintextLength == null) {
      throw ArgumentError('encrypted staging requires a known source length');
    }
    final expectedSize = encryptedSize(
      BigInt.from(plaintextLength),
      options.chunkSize,
    );
    final transientBytes = BigInt.from(2 * options.chunkSize + 40);
    if (expectedSize + transientBytes > BigInt.from(maximumBytes)) {
      throw StateError('encrypted object exceeds the staging byte budget');
    }
    final encrypted = Uint8List(expectedSize.toInt());
    var offset = 0;
    await for (final chunk in encryptStream(source.open(), options)) {
      if (offset + chunk.length > encrypted.length) {
        throw StateError('encrypted staging size mismatch');
      }
      encrypted.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }
    if (offset != encrypted.length) {
      throw StateError('encrypted staging size mismatch');
    }
    return EncryptedTransferSource._(
      encrypted,
      source.name,
      'application/octet-stream',
    );
  }

  final Uint8List _encrypted;
  final String? _name;
  final String? _contentType;

  @override
  int get length => _encrypted.length;

  @override
  bool get isReplayable => true;

  @override
  String? get name => _name;

  @override
  String? get contentType => _contentType;

  @override
  Stream<List<int>> open({int start = 0, int? length}) async* {
    RangeError.checkNotNegative(start, 'start');
    if (length != null) {
      RangeError.checkNotNegative(length, 'length');
    }
    if (start > _encrypted.length) {
      throw RangeError.range(start, 0, _encrypted.length, 'start');
    }
    final selectedLength = length ?? _encrypted.length - start;
    if (selectedLength > _encrypted.length - start) {
      throw RangeError.range(
        selectedLength,
        0,
        _encrypted.length - start,
        'length',
      );
    }
    yield Uint8List.sublistView(_encrypted, start, start + selectedLength);
  }
}
