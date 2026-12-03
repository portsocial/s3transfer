import 'package:s3_transfer/s3_transfer.dart';

final class FileTransferDestination extends TransferDestination {
  const FileTransferDestination(this.path);

  final String path;

  @override
  Future<TransferSink> open() {
    throw UnsupportedError(
      'native file destinations are unavailable in a browser; '
      'use BrowserBlobTransferDestination',
    );
  }
}
