import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'destination.dart';
import 'errors.dart';
import 'source.dart';

final class BrowserBlobTransferSource extends TransferSource {
  BrowserBlobTransferSource(this.blob, {this.name, String? contentType})
    : contentType = contentType ?? (blob.type.isEmpty ? null : blob.type);

  final web.Blob blob;

  @override
  int get length => blob.size;

  @override
  bool get isReplayable => true;

  @override
  final String? name;

  @override
  final String? contentType;

  @override
  Stream<List<int>> open({int start = 0, int? length}) async* {
    RangeError.checkNotNegative(start, 'start');
    if (start > blob.size) {
      throw RangeError.range(start, 0, blob.size, 'start');
    }
    final rangeLength = length ?? blob.size - start;
    RangeError.checkNotNegative(rangeLength, 'length');
    if (rangeLength > blob.size - start) {
      throw RangeError.range(rangeLength, 0, blob.size - start, 'length');
    }
    final reader =
        blob.slice(start, start + rangeLength).stream().getReader()
            as web.ReadableStreamDefaultReader;
    var done = false;
    try {
      while (!done) {
        final result = await reader.read().toDart;
        done = result.done;
        if (!done) {
          yield (result.value! as JSUint8Array).toDart;
        }
      }
    } finally {
      if (!done) {
        await reader.cancel().toDart;
      }
      reader.releaseLock();
    }
  }
}

final class BrowserBlobTransferDestination extends TransferDestination {
  BrowserBlobTransferDestination({this.maxBytes = 64 * 1024 * 1024}) {
    if (maxBytes < 0) {
      throw ArgumentError.value(maxBytes, 'maxBytes', 'must not be negative');
    }
  }

  final int maxBytes;
  final List<Uint8List> _chunks = [];
  int _bufferedBytes = 0;
  web.Blob? _blob;
  _BrowserBlobTransferSink? _activeSink;

  web.Blob get blob {
    final value = _blob;
    if (value == null) {
      throw StateError('destination has not committed a Blob');
    }
    return value;
  }

  @override
  Future<TransferSink> open() async {
    if (_activeSink != null) {
      throw StateError('destination is already open');
    }
    _chunks.clear();
    _bufferedBytes = 0;
    _blob = null;
    final sink = _BrowserBlobTransferSink(this);
    _activeSink = sink;
    return sink;
  }

  void _add(List<int> bytes) {
    if (bytes.length > maxBytes - _bufferedBytes) {
      throw S3TransferCapacityException(
        'browser Blob destination exceeded its $maxBytes byte limit',
      );
    }
    _chunks.add(Uint8List.fromList(bytes));
    _bufferedBytes += bytes.length;
  }

  void _commit(_BrowserBlobTransferSink sink) {
    if (!identical(_activeSink, sink)) {
      return;
    }
    final parts = <JSAny>[for (final chunk in _chunks) chunk.toJS].toJS;
    _blob = web.Blob(parts);
    _chunks.clear();
    _bufferedBytes = 0;
    _activeSink = null;
  }

  void _abort(_BrowserBlobTransferSink sink) {
    if (!identical(_activeSink, sink)) {
      return;
    }
    _chunks.clear();
    _bufferedBytes = 0;
    _blob = null;
    _activeSink = null;
  }
}

final class _BrowserBlobTransferSink implements TransferSink {
  _BrowserBlobTransferSink(this._destination);

  final BrowserBlobTransferDestination _destination;
  bool _closed = false;

  @override
  Future<void> add(List<int> bytes) async {
    _ensureOpen();
    _destination._add(bytes);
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
      throw StateError('browser destination sink is closed');
    }
  }
}
