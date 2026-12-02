import 'package:s3_transfer/s3_transfer.dart';

void main() {
  final source = TransferSource.bytes([1, 2, 3]);
  print('transfer bytes: ${source.length}');
}
