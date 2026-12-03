import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:grpc/grpc.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:s3_transfer/src/generated/s3transfer/v1/transfer.pbgrpc.dart'
    as pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';
import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';

void main() {
  group('gRPC single PUT', () {
    late FakeTransferRpc rpc;
    late S3TransferClient client;
    late int putCount;
    late int putStatus;

    setUp(() {
      rpc = FakeTransferRpc()
        ..initializeResponse = pb.InitializeTransferResponse(
          transferId: 'server-transfer',
          objectId: 'object',
          strategy: pb.TransferStrategy.TRANSFER_STRATEGY_SINGLE_PUT,
          singlePut: pb.SinglePutAuthorization(
            request: _signedRequest('/object'),
          ),
        );
      putCount = 0;
      putStatus = 200;
      client = S3TransferClient(
        authorizationProvider: GrpcTransferAuthorizationProvider(rpc: rpc),
        transport: DartHttpTransferTransport(
          client: MockClient((request) async {
            expect(request.method, 'PUT');
            expect(rpc.completeRequest, isNull);
            putCount++;
            return http.Response('', putStatus);
          }),
        ),
      );
      addTearDown(client.close);
    });

    TransferHandle upload() =>
        client.upload(source: TransferSource.bytes([1]), objectId: 'object');

    test(
      'waits for completion using the server transfer ID and no parts',
      () async {
        final completionStarted = Completer<void>();
        final releaseCompletion = Completer<void>();
        rpc.beforeCompletion = () {
          completionStarted.complete();
          return releaseCompletion.future;
        };

        final handle = upload();
        try {
          await Future.any<void>([
            completionStarted.future,
            handle.result.then<void>((_) {}),
          ]);
          expect(handle.state, TransferState.finalizing);
          expect(rpc.completeRequest?.transferId, 'server-transfer');
          expect(rpc.completeRequest?.parts, isEmpty);
        } finally {
          releaseCompletion.complete();
        }

        await handle.result;
        expect(handle.state, TransferState.completed);
        expect(putCount, 1);
      },
    );

    test('skips completion when the PUT fails', () async {
      putStatus = 403;

      await expectLater(
        upload().result,
        throwsA(isA<S3TransferTransportException>()),
      );
      expect(rpc.completeRequest, isNull);
      expect(putCount, 1);
    });

    test(
      'fails the transfer without repeating the PUT when completion fails',
      () async {
        rpc.beforeCompletion = () async {
          throw GrpcError.unavailable('completion unavailable');
        };

        final handle = upload();
        await expectLater(
          handle.result,
          throwsA(isA<S3TransferAuthorizationException>()),
        );
        expect(handle.state, TransferState.failed);
        expect(putCount, 1);
      },
    );
  });

  test('maps multipart authorization and encryption from protobuf', () async {
    final rpc = FakeTransferRpc()
      ..initializeResponse = pb.InitializeTransferResponse(
        transferId: 'transfer',
        objectId: 'object',
        strategy: pb.TransferStrategy.TRANSFER_STRATEGY_MULTIPART,
        multipart: pb.MultipartAuthorization(
          uploadId: 'upload',
          partSize: Int64(5 * 1024 * 1024),
          maximumPartCount: 1000,
          initialParts: [
            pb.UploadPartAuthorization(
              partNumber: 1,
              request: _signedRequest('/part/1'),
            ),
          ],
        ),
        encryption: pb.EncryptionAuthorization(
          algorithm: pb.EncryptionAlgorithm.ENCRYPTION_ALGORITHM_AES_256_GCM,
          key: List<int>.filled(32, 1),
          contextId: List<int>.filled(16, 2),
          chunkSize: 64 * 1024,
        ),
      );
    final provider = GrpcTransferAuthorizationProvider(rpc: rpc);

    final initialization = await provider.initializeUpload(
      const UploadAuthorizationRequest(
        clientTransferId: 'client-transfer',
        objectId: 'object',
        size: 6 * 1024 * 1024,
        contentType: 'application/octet-stream',
        encryption: TransferEncryptionAlgorithm.aes256Gcm,
        preferredPartSize: 5 * 1024 * 1024,
        maximumPartCount: 1000,
      ),
    );

    expect(initialization.strategy, TransferUploadStrategy.multipart);
    expect(initialization.initialParts.single.partNumber, 1);
    expect(initialization.encryption!.key, everyElement(1));
    expect(rpc.initializeRequest!.plaintextSize.toInt(), 6 * 1024 * 1024);
  });

  test('maps authorized download and 64-bit size without int loss', () async {
    final rpc = FakeTransferRpc()
      ..downloadResponse = pb.AuthorizeDownloadResponse(
        transferId: 'download-transfer',
        request: _signedRequest(
          '/object',
          method: pb.HttpMethod.HTTP_METHOD_GET,
        ),
        versionId: 'version',
        objectSize: Int64.parseInt('5000000000000'),
      );
    final provider = GrpcTransferAuthorizationProvider(rpc: rpc);

    final authorization = await provider.authorizeDownload(
      DownloadAuthorizationRequest(
        clientTransferId: 'download-client',
        objectId: 'object',
        rangeStart: BigInt.from(10),
        rangeEnd: BigInt.from(20),
      ),
    );

    expect(authorization.request.method, TransferHttpMethod.get);
    expect(authorization.objectSize, BigInt.from(5000000000000));
    expect(rpc.downloadRequest!.rangeStart.toString(), '10');
  });

  test('maps multipart lifecycle operations', () async {
    final rpc = FakeTransferRpc()
      ..presignResponse = pb.PresignPartsResponse(
        parts: [
          pb.UploadPartAuthorization(
            partNumber: 3,
            request: _signedRequest('/3'),
          ),
        ],
      )
      ..listResponse = pb.ListPartsResponse(
        parts: [
          pb.UploadedPart(partNumber: 1, etag: '"etag"', size: Int64(100)),
        ],
      )
      ..completeResponse = pb.CompleteTransferResponse(
        objectId: 'completed-object',
        versionId: 'version',
        etag: '"complete"',
      );
    final provider = GrpcTransferAuthorizationProvider(rpc: rpc);

    final parts = await provider.presignParts(
      const PresignPartsRequest(
        transferId: 'transfer',
        objectId: 'object',
        uploadId: 'upload',
        partNumbers: [3],
      ),
    );
    final uploaded = await provider.listParts(
      const ListPartsRequest(
        transferId: 'transfer',
        objectId: 'object',
        uploadId: 'upload',
      ),
    );
    final completion = await provider.completeMultipart(
      const MultipartCompleteRequest(
        transferId: 'transfer',
        objectId: 'object',
        uploadId: 'upload',
        parts: [UploadedTransferPart(partNumber: 1, etag: '"etag"', size: 100)],
      ),
    );
    await provider.abortMultipart(
      const AbortMultipartRequest(
        transferId: 'transfer',
        objectId: 'object',
        uploadId: 'upload',
      ),
    );

    expect(parts.single.partNumber, 3);
    expect(uploaded.single.size, 100);
    expect(completion.objectId, 'completed-object');
    expect(rpc.presignRequest!.partNumbers, [3]);
    expect(rpc.listRequest!.transferId, 'transfer');
    expect(rpc.completeRequest!.parts.single.etag, '"etag"');
    expect(rpc.abortRequest!.transferId, 'transfer');
  });

  test('rejects malformed encryption authorization', () async {
    final rpc = FakeTransferRpc()
      ..downloadResponse = pb.AuthorizeDownloadResponse(
        transferId: 'transfer',
        request: _signedRequest(
          '/object',
          method: pb.HttpMethod.HTTP_METHOD_GET,
        ),
        encryption: pb.EncryptionAuthorization(
          algorithm: pb.EncryptionAlgorithm.ENCRYPTION_ALGORITHM_AES_256_GCM,
          key: [1],
          contextId: [2],
          chunkSize: 0,
        ),
      );
    final provider = GrpcTransferAuthorizationProvider(rpc: rpc);

    await expectLater(
      provider.authorizeDownload(
        const DownloadAuthorizationRequest(
          clientTransferId: 'client',
          objectId: 'object',
        ),
      ),
      throwsA(isA<S3TransferAuthorizationException>()),
    );
  });

  test('rejects insecure gRPC endpoints outside loopback', () {
    expect(
      () => GrpcTransferAuthorizationProvider.native(
        host: 'authorization.example.test',
        port: 50051,
        secure: false,
      ),
      throwsA(isA<S3TransferConfigurationException>()),
    );
    expect(
      () => GrpcTransferAuthorizationProvider.web(
        endpoint: Uri.parse('http://authorization.example.test'),
      ),
      throwsA(isA<S3TransferConfigurationException>()),
    );
    expect(
      () => GrpcTransferAuthorizationProvider.web(
        endpoint: Uri.parse('https:relative-rpc'),
      ),
      throwsA(isA<S3TransferConfigurationException>()),
    );
  });

  test('sanitizes gRPC errors', () async {
    final provider = GrpcTransferAuthorizationProvider(
      rpc: FakeTransferRpc()
        ..initializeError = GrpcError.invalidArgument(
          'sensitive backend detail',
        ),
    );

    await expectLater(
      provider.initializeUpload(
        const UploadAuthorizationRequest(
          clientTransferId: 'client',
          objectId: 'object',
          size: 1,
          contentType: null,
          encryption: TransferEncryptionAlgorithm.none,
          preferredPartSize: 5 * 1024 * 1024,
          maximumPartCount: 1000,
        ),
      ),
      throwsA(
        isA<S3TransferAuthorizationException>().having(
          (error) => error.toString(),
          'safe message',
          isNot(contains('sensitive')),
        ),
      ),
    );
  });
}

pb.SignedRequest _signedRequest(
  String path, {
  pb.HttpMethod method = pb.HttpMethod.HTTP_METHOD_PUT,
}) {
  return pb.SignedRequest(
    url: 'https://storage.example.test$path?signature=opaque',
    method: method,
    expiresAt: Timestamp(seconds: Int64(4102444800)),
    headers: [pb.HttpHeader(name: 'x-test', value: 'value')],
  );
}

class FakeTransferRpc implements TransferServiceRpc {
  pb.InitializeTransferResponse? initializeResponse;
  pb.PresignPartsResponse? presignResponse;
  pb.ListPartsResponse? listResponse;
  pb.CompleteTransferResponse? completeResponse;
  Future<void> Function()? beforeCompletion;
  Object? initializeError;
  pb.AuthorizeDownloadResponse? downloadResponse;
  pb.InitializeTransferRequest? initializeRequest;
  pb.AuthorizeDownloadRequest? downloadRequest;
  pb.PresignPartsRequest? presignRequest;
  pb.ListPartsRequest? listRequest;
  pb.CompleteTransferRequest? completeRequest;
  pb.AbortTransferRequest? abortRequest;

  @override
  Future<pb.AbortTransferResponse> abortTransfer(
    pb.AbortTransferRequest request,
  ) async {
    abortRequest = request;
    return pb.AbortTransferResponse();
  }

  @override
  Future<pb.AuthorizeDownloadResponse> authorizeDownload(
    pb.AuthorizeDownloadRequest request,
  ) async {
    downloadRequest = request;
    return downloadResponse ?? pb.AuthorizeDownloadResponse();
  }

  @override
  Future<pb.CompleteTransferResponse> completeTransfer(
    pb.CompleteTransferRequest request,
  ) async {
    completeRequest = request;
    final beforeCompletion = this.beforeCompletion;
    if (beforeCompletion != null) {
      await beforeCompletion();
    }
    return completeResponse ?? pb.CompleteTransferResponse();
  }

  @override
  Future<pb.InitializeTransferResponse> initializeTransfer(
    pb.InitializeTransferRequest request,
  ) async {
    initializeRequest = request;
    if (initializeError != null) {
      throw initializeError!;
    }
    return initializeResponse ?? pb.InitializeTransferResponse();
  }

  @override
  Future<pb.ListPartsResponse> listParts(pb.ListPartsRequest request) async {
    listRequest = request;
    return listResponse ?? pb.ListPartsResponse();
  }

  @override
  Future<pb.PresignPartsResponse> presignParts(
    pb.PresignPartsRequest request,
  ) async {
    presignRequest = request;
    return presignResponse ?? pb.PresignPartsResponse();
  }
}
