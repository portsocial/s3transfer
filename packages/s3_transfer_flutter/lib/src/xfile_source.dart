import 'package:cross_file/cross_file.dart';
import 'package:s3_transfer/s3_transfer.dart';

final class XFileTransferSource extends TransferSource {
  XFileTransferSource._(this.file, this.length, {String? contentType})
    : name = file.name,
      contentType = contentType ?? file.mimeType;

  static Future<XFileTransferSource> create(
    XFile file, {
    String? contentType,
  }) async {
    return XFileTransferSource._(
      file,
      await file.length(),
      contentType: contentType,
    );
  }

  final XFile file;

  @override
  final int length;

  @override
  bool get isReplayable => true;

  @override
  final String? name;

  @override
  final String? contentType;

  @override
  Stream<List<int>> open({int start = 0, int? length}) {
    RangeError.checkNotNegative(start, 'start');
    if (start > this.length) {
      throw RangeError.range(start, 0, this.length, 'start');
    }
    final rangeLength = length ?? this.length - start;
    RangeError.checkNotNegative(rangeLength, 'length');
    if (rangeLength > this.length - start) {
      throw RangeError.range(rangeLength, 0, this.length - start, 'length');
    }
    return file.openRead(start, start + rangeLength);
  }
}
