import 'dart:typed_data';

/// A replayable or one-shot source of transfer bytes.
abstract base class TransferSource {
  const TransferSource();

  factory TransferSource.bytes(
    List<int> bytes, {
    String? name,
    String? contentType,
  }) = BytesTransferSource;

  factory TransferSource.stream(
    Stream<List<int>> stream, {
    int? length,
    String? name,
    String? contentType,
  }) = StreamTransferSource;

  /// Logical byte length, if known without consuming the source.
  int? get length;

  /// Whether [open] can reproduce the same bytes for retries.
  bool get isReplayable;

  String? get name;

  String? get contentType;

  /// Opens a range without consuming unrelated source bytes.
  Stream<List<int>> open({int start = 0, int? length});
}

/// Immutable in-memory source suitable for direct transfers and tests.
final class BytesTransferSource extends TransferSource {
  BytesTransferSource(List<int> bytes, {this.name, this.contentType})
    : _bytes = Uint8List.fromList(bytes);

  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  bool get isReplayable => true;

  @override
  final String? name;

  @override
  final String? contentType;

  @override
  Stream<List<int>> open({int start = 0, int? length}) {
    RangeError.checkNotNegative(start, 'start');
    if (start > _bytes.length) {
      throw RangeError.range(start, 0, _bytes.length, 'start');
    }
    final rangeLength = length ?? _bytes.length - start;
    RangeError.checkNotNegative(rangeLength, 'length');
    if (rangeLength > _bytes.length - start) {
      throw RangeError.range(rangeLength, 0, _bytes.length - start, 'length');
    }
    return Stream<List<int>>.value(
      Uint8List.sublistView(_bytes, start, start + rangeLength),
    );
  }
}

/// One-shot stream source. It is intentionally ineligible for unsafe retries.
final class StreamTransferSource extends TransferSource {
  StreamTransferSource(
    this._stream, {
    this.length,
    this.name,
    this.contentType,
  });

  final Stream<List<int>> _stream;
  bool _opened = false;

  @override
  final int? length;

  @override
  bool get isReplayable => false;

  @override
  final String? name;

  @override
  final String? contentType;

  @override
  Stream<List<int>> open({int start = 0, int? length}) {
    if (start != 0 || length != null) {
      throw UnsupportedError('one-shot stream sources do not support ranges');
    }
    if (_opened) {
      throw StateError('one-shot stream source was already opened');
    }
    _opened = true;
    return _stream;
  }
}
