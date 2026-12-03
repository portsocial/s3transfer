@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';

void main() {
  test('Dart client authorizes transfers and round-trips an encrypted single PUT against Go gRPC', () async {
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

    late final List<int> storedBytes;
    final client = S3TransferClient(
      authorizationProvider: provider,
      transport: DartHttpTransferTransport(
        client: MockClient((request) async {
          if (request.method == 'PUT') {
            storedBytes = request.bodyBytes;
            return http.Response('', 200);
          }
          expect(request.method, 'GET');
          return http.Response.bytes(storedBytes, 200);
        }),
      ),
    );
    addTearDown(client.close);
    const plaintext = [10, 20, 30];
    final uploaded = await client
        .upload(
          source: TransferSource.bytes(plaintext),
          objectId: 'encrypted-object',
          encryption: TransferEncryptionAlgorithm.aes256Gcm,
        )
        .result;
    expect(uploaded.encrypted, isTrue);
    expect(storedBytes, isNot(orderedEquals(plaintext)));

    final destination = MemoryTransferDestination();
    final downloaded = await client
        .download(destination: destination, objectId: uploaded.objectId)
        .result;

    expect(destination.bytes, orderedEquals(plaintext));
    expect(downloaded.encrypted, isTrue);
  });
}
