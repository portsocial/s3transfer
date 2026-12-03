import 'dart:typed_data';

import 'errors.dart';

/// A destination for streaming download bytes.
abstract base class TransferDestination {
  const TransferDestination();

  static MemoryTransferDestination memory({int? maxBytes}) =>
      MemoryTransferDestination(maxBytes: maxBytes);

  Future<TransferSink> open();
}

/// Backpressure-aware destination writer.
abstract interface class TransferSink {
  Future<void> add(List<int> bytes);

  Future<void> commit();

  Future<void> abort();
}

/// In-memory destination intended for bounded payloads and tests.
final class MemoryTransferDestination extends TransferDestination {
  MemoryTransferDestination({int? maxBytes})
    : maxBytes = maxBytes ?? 64 * 1024 * 1024 {
    if (this.maxBytes < 0) {
      throw ArgumentError.value(maxBytes, 'maxBytes', 'must not be negative');
    }
  }

  final int maxBytes;
  final List<int> _bytes = <int>[];
  bool _committed = false;
  _MemoryTransferSink? _activeSink;

  @override
  Future<TransferSink> open() async {
    if (_activeSink != null) {
      throw StateError('destination is already open');
    }
    _bytes.clear();
    _committed = false;
    final sink = _MemoryTransferSink(this);
    _activeSink = sink;
    return sink;
  }

  Uint8List get bytes => Uint8List.fromList(_bytes);

  bool get isCommitted => _committed;

  void _write(List<int> bytes) {
    if (bytes.length > maxBytes - _bytes.length) {
      throw S3TransferCapacityException(
        'memory destination exceeded its $maxBytes byte limit',
      );
    }
    _bytes.addAll(bytes);
  }

  void _commit(_MemoryTransferSink sink) {
    if (!identical(sink, _activeSink)) {
      return;
    }
    _committed = true;
    _activeSink = null;
  }

  void _abort(_MemoryTransferSink sink) {
    if (!identical(sink, _activeSink)) {
      return;
    }
    _bytes.clear();
    _committed = false;
    _activeSink = null;
  }
}

final class _MemoryTransferSink implements TransferSink {
  _MemoryTransferSink(this._destination);

  final MemoryTransferDestination _destination;
  bool _closed = false;

  @override
  Future<void> add(List<int> bytes) async {
    _ensureOpen();
    _destination._write(bytes);
  }

  @override
  Future<void> commit() async {
    _ensureOpen();
    _closed = true;
    _destination._commit(this);
  }

  @override
  Future<void> abort() async {
    if (_closed) {
      return;
    }
    _closed = true;
    _destination._abort(this);
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('destination sink is closed');
    }
  }
}
