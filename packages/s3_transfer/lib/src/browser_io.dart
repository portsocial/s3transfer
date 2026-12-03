import 'destination.dart';
import 'source.dart';

final class BrowserBlobTransferSource extends TransferSource {
  const BrowserBlobTransferSource(
    Object blob, {
    String? name,
    String? contentType,
  });

  @override
  int get length =>
      throw UnsupportedError('browser Blob sources require the web platform');

  @override
  bool get isReplayable => false;

  @override
  String? get name => null;

  @override
  String? get contentType => null;

  @override
  Stream<List<int>> open({int start = 0, int? length}) {
    throw UnsupportedError('browser Blob sources require the web platform');
  }
}

final class BrowserBlobTransferDestination extends TransferDestination {
  const BrowserBlobTransferDestination({this.maxBytes = 64 * 1024 * 1024});

  final int maxBytes;

  Object get blob => throw UnsupportedError(
    'browser Blob destinations require the web platform',
  );

  @override
  Future<TransferSink> open() {
    throw UnsupportedError(
      'browser Blob destinations require the web platform',
    );
  }
}
