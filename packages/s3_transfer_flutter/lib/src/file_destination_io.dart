import 'dart:io';
import 'dart:typed_data';

import 'package:s3_transfer/s3_transfer.dart';

final class FileTransferDestination extends TransferDestination {
  FileTransferDestination(this.path);

  final String path;

  @override
  Future<TransferSink> open() async {
    final target = File(path);
    await target.parent.create(recursive: true);
    final tempDirectory = await target.parent.createTemp(
      '.${target.uri.pathSegments.last}.',
    );
    final tempFile = File('${tempDirectory.path}/download.part');
    return _FileTransferSink(target, tempDirectory, tempFile);
  }
}

final class _FileTransferSink implements TransferSink {
  _FileTransferSink(this._target, this._tempDirectory, this._tempFile);

  final File _target;
  final Directory _tempDirectory;
  final File _tempFile;
  RandomAccessFile? _file;
  bool _closed = false;

  Future<void> _open() async {
    _file ??= await _tempFile.open(mode: FileMode.writeOnly);
  }

  @override
  Future<void> add(List<int> bytes) async {
    _ensureOpen();
    await _open();
    await _file!.writeFrom(Uint8List.fromList(bytes));
  }

  @override
  Future<void> commit() async {
    _ensureOpen();
    await _open();
    await _file!.close();
    _file = null;
    _closed = true;
    try {
      await _tempFile.rename(_target.path);
      await _tempDirectory.delete();
    } catch (_) {
      await abort();
      rethrow;
    }
  }

  @override
  Future<void> abort() async {
    if (!_closed && _file != null) {
      await _file!.close();
    }
    _closed = true;
    _file = null;
    if (await _tempDirectory.exists()) {
      await _tempDirectory.delete(recursive: true);
    }
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('file destination sink is closed');
    }
  }
}
