@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';

void main() {
  test(
    'Dart provider authorizes uploads and downloads against Go gRPC',
    () async {
      final repository = Directory.current.parent.parent;
      final process = await Process.start('go', const [
        'run',
        './go/integration/grpcfixture',
      ], workingDirectory: repository.path);
      addTearDown(() async {
        process.kill();
        await process.exitCode;
      });
      final address = await process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 30));
      final separator = address.lastIndexOf(':');
      final provider = GrpcTransferAuthorizationProvider.native(
        host: address.substring(0, separator),
        port: int.parse(address.substring(separator + 1)),
        secure: false,
        requestTimeout: const Duration(seconds: 5),
      );
      addTearDown(provider.close);

      final upload = await provider.initializeUpload(
        const UploadAuthorizationRequest(
          clientTransferId: 'dart-upload',
          objectId: 'object',
          size: 3,
          contentType: 'application/octet-stream',
          encryption: TransferEncryptionAlgorithm.none,
          preferredPartSize: 5 * 1024 * 1024,
          maximumPartCount: 1000,
        ),
      );
      final download = await provider.authorizeDownload(
        const DownloadAuthorizationRequest(
          clientTransferId: 'dart-download',
          objectId: 'object',
        ),
      );

      expect(upload.singleRequest!.method, TransferHttpMethod.put);
      expect(upload.singleRequest!.headers['x-fixture'], 'signed');
      expect(download.request.method, TransferHttpMethod.get);
    },
  );
}
