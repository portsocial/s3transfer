import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';

void main() {
  group('multipart client', () {
    test(
      'uploads ranges concurrently and completes the exact manifest',
      () async {
        final server = await _MultipartServer.start(
          partDelay: const Duration(milliseconds: 10),
        );
        addTearDown(server.close);
        final provider = FakeAuthorizationProvider(server.url);
        final client = S3TransferClient(
          transport: DartHttpTransferTransport(
            policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
          ),
          authorizationProvider: provider,
          options: const TransferOptions(
            multipartThreshold: 1024,
            preferredPartSize: 5 * 1024 * 1024,
            maxConcurrentPartsPerTransfer: 2,
            maxConcurrentTransfers: 1,
            maxConcurrentRequests: 4,
            maxBufferedBytes: 12 * 1024 * 1024,
          ),
        );
        addTearDown(client.close);
        final data = Uint8List.fromList(
          List<int>.generate(12 * 1024 * 1024, (index) => index % 251),
        );

        final handle = client.upload(
          source: TransferSource.bytes(data),
          objectId: 'multipart-object',
        );
        var maximumActiveParts = 0;
        handle.progress.listen((progress) {
          if (progress.activePartCount > maximumActiveParts) {
            maximumActiveParts = progress.activePartCount;
          }
        });
        final result = await handle.result;

        expect(result.bytesTransferred, data.length);
        expect(server.uploaded.expand((part) => part).toList(), data);
        expect(server.maximumActive, lessThanOrEqualTo(2));
        expect(provider.completed, isNotNull);
        expect(
          provider.completed!.parts.map((part) => part.partNumber),
          orderedEquals([1, 2, 3]),
        );
        expect(
          provider.completed!.parts.map((part) => part.size),
          orderedEquals([5 * 1024 * 1024, 5 * 1024 * 1024, 2 * 1024 * 1024]),
        );
        expect(provider.aborted, isFalse);
        expect(maximumActiveParts, 2);
      },
    );

    test('encrypts multipart content and remains decryptable', () async {
      final server = await _MultipartServer.start();
      addTearDown(server.close);
      final key = Uint8List.fromList(List<int>.generate(32, (index) => index));
      final context = Uint8List.fromList(
        List<int>.generate(16, (index) => 16 + index),
      );
      final provider = FakeAuthorizationProvider(server.url)
        ..encryption = TransferEncryptionAuthorization(
          algorithm: TransferEncryptionAlgorithm.aes256Gcm,
          key: key,
          contextId: context,
          chunkSize: 64 * 1024,
        );
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 2,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 4,
          maxBufferedBytes: 12 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final plaintext = Uint8List.fromList(
        List<int>.generate(6 * 1024 * 1024, (index) => index % 251),
      );

      final result = await client
          .upload(
            source: TransferSource.bytes(plaintext),
            objectId: 'encrypted-multipart',
            encryption: TransferEncryptionAlgorithm.aes256Gcm,
          )
          .result;
      final ciphertext = Uint8List.fromList(
        server.uploaded.expand((part) => part).toList(),
      );
      final decrypted = await decryptBytes(
        ciphertext,
        key: key,
        expectedContextId: context,
        maxPlaintextBytes: BigInt.from(plaintext.length),
      );

      expect(decrypted, plaintext);
      expect(result.encrypted, isTrue);
    });

    test('aborts multipart state on part failure', () async {
      final server = await _MultipartServer.start(failPart: 2);
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 1,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 1,
          maxBufferedBytes: 5 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(5 * 1024 * 1024 + 1)),
        objectId: 'failing-object',
      );

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferTransportException>()),
      );
      expect(provider.aborted, isTrue);
      expect(handle.state, TransferState.failed);
    });

    test('aborts initialization cleanup when later presigning fails', () async {
      final server = await _MultipartServer.start();
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url)
        ..failPresign = true;
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 2,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 4,
          maxBufferedBytes: 10 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(12 * 1024 * 1024)),
        objectId: 'presign-failure',
      );

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferConfigurationException>()),
      );
      expect(provider.aborted, isTrue);
    });

    test('validates malformed part sizing before uploading', () async {
      final server = await _MultipartServer.start();
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url)..partSize = 0;
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 2,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 4,
          maxBufferedBytes: 10 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(10 * 1024 * 1024)),
        objectId: 'invalid-size',
      );

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferAuthorizationException>()),
      );
      expect(provider.aborted, isTrue);
      expect(server.uploaded, isEmpty);
    });

    test('aborts when AES intent lacks encryption authorization', () async {
      final server = await _MultipartServer.start();
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 1,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 2,
          maxBufferedBytes: 6 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(5 * 1024 * 1024)),
        objectId: 'missing-encryption',
        encryption: TransferEncryptionAlgorithm.aes256Gcm,
      );

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferAuthorizationException>()),
      );
      expect(provider.aborted, isTrue);
    });

    test('aborts when encrypted staging exceeds the byte budget', () async {
      final server = await _MultipartServer.start();
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url)
        ..encryption = TransferEncryptionAuthorization(
          algorithm: TransferEncryptionAlgorithm.aes256Gcm,
          key: Uint8List(32),
          contextId: Uint8List(16),
          chunkSize: 64 * 1024,
        );
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 1,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 2,
          maxBufferedBytes: 5 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(5 * 1024 * 1024)),
        objectId: 'staging-budget',
        encryption: TransferEncryptionAlgorithm.aes256Gcm,
      );

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferCapacityException>()),
      );
      expect(provider.aborted, isTrue);
    });

    test('abort cleanup failure overrides cancellation as failed', () async {
      final server = await _MultipartServer.start(
        partDelay: const Duration(milliseconds: 100),
      );
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url)
        ..abortThrows = true;
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 2,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 1,
          maxBufferedBytes: 10 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(12 * 1024 * 1024)),
        objectId: 'abort-cleanup',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await handle.cancel();

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferCleanupException>()),
      );
      expect(handle.state, TransferState.failed);
    });

    test('cancellation aborts before multipart completion', () async {
      final server = await _MultipartServer.start(
        partDelay: const Duration(milliseconds: 100),
      );
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 2,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 2,
          maxBufferedBytes: 10 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(12 * 1024 * 1024)),
        objectId: 'cancelled-multipart',
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await handle.cancel();

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferCancelledException>()),
      );
      expect(provider.aborted, isTrue);
      expect(handle.state, TransferState.cancelled);
      expect(provider.completed, isNull);
    });

    test('cancellation while provider completion is pending aborts', () async {
      final server = await _MultipartServer.start();
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url)
        ..completionGate = Completer<void>()
        ..failCompletionAfterGate = true;
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 2,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 1,
          maxBufferedBytes: 10 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(10 * 1024 * 1024)),
        objectId: 'pending-completion',
      );
      await provider.completionStarted.future;
      await handle.cancel();
      provider.completionGate!.complete();

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferCancelledException>()),
      );
      expect(provider.aborted, isTrue);
      expect(handle.state, TransferState.cancelled);
    });

    test('provider completion success wins the commit race', () async {
      final server = await _MultipartServer.start();
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url)
        ..completionGate = Completer<void>();
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 2,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 1,
          maxBufferedBytes: 10 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List(10 * 1024 * 1024)),
        objectId: 'committed-during-cancel',
      );
      await provider.completionStarted.future;
      await handle.cancel();
      provider.completionGate!.complete();

      final result = await handle.result;
      expect(result.objectId, 'committed-during-cancel');
      expect(provider.aborted, isFalse);
      expect(handle.state, TransferState.completed);
    });

    test('enforces aggregate transfer concurrency', () async {
      final server = await _MultipartServer.start(
        partDelay: const Duration(milliseconds: 30),
      );
      addTearDown(server.close);
      final provider = FakeAuthorizationProvider(server.url);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        authorizationProvider: provider,
        options: const TransferOptions(
          multipartThreshold: 0,
          preferredPartSize: 5 * 1024 * 1024,
          maxConcurrentPartsPerTransfer: 2,
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 4,
          maxBufferedBytes: 10 * 1024 * 1024,
        ),
      );
      addTearDown(client.close);

      await Future.wait([
        client
            .upload(
              source: TransferSource.bytes(Uint8List(10 * 1024 * 1024)),
              objectId: 'first',
            )
            .result,
        client
            .upload(
              source: TransferSource.bytes(Uint8List(10 * 1024 * 1024)),
              objectId: 'second',
            )
            .result,
      ]);
      expect(server.maximumActive, lessThanOrEqualTo(2));
    });
  });
}

final class FakeAuthorizationProvider implements TransferAuthorizationProvider {
  FakeAuthorizationProvider(this.baseUrl);

  final String baseUrl;
  MultipartCompleteRequest? completed;
  bool aborted = false;
  bool failPresign = false;
  bool abortThrows = false;
  final Completer<void> completionStarted = Completer<void>();
  Completer<void>? completionGate;
  bool failCompletionAfterGate = false;
  int partSize = 5 * 1024 * 1024;
  TransferEncryptionAuthorization? encryption;
  int requestedPart = 0;

  @override
  Future<UploadInitialization> initializeUpload(
    UploadAuthorizationRequest request,
  ) async {
    final partCount = (request.size! / max(partSize, 1)).ceil();
    return UploadInitialization.multipart(
      transferId: 'transfer-${request.objectId}',
      objectId: request.objectId,
      uploadId: 'upload-${request.objectId}',
      partSize: partSize,
      maximumPartCount: 1000,
      initialParts: [_part(1), if (partCount > 1) _part(2)],
      encryption: encryption,
    );
  }

  @override
  Future<List<PresignedUploadPart>> presignParts(
    PresignPartsRequest request,
  ) async {
    if (failPresign) {
      throw const S3TransferConfigurationException('test presign failure');
    }
    return request.partNumbers.map(_part).toList(growable: false);
  }

  @override
  Future<List<UploadedTransferPart>> listParts(ListPartsRequest request) async {
    return const [];
  }

  @override
  Future<MultipartCompletion> completeMultipart(
    MultipartCompleteRequest request,
  ) async {
    if (!completionStarted.isCompleted) {
      completionStarted.complete();
    }
    await completionGate?.future;
    if (failCompletionAfterGate) {
      throw const S3TransferConfigurationException('completion did not commit');
    }
    completed = request;
    return MultipartCompletion(
      objectId: request.objectId,
      etag: '"complete"',
      versionId: 'version',
    );
  }

  @override
  Future<void> abortMultipart(AbortMultipartRequest request) async {
    aborted = true;
    if (abortThrows) {
      throw const S3TransferAuthorizationException('test abort failure');
    }
  }

  PresignedUploadPart _part(int partNumber) {
    requestedPart++;
    return PresignedUploadPart(
      partNumber: partNumber,
      request: PresignedTransferRequest(
        url: '$baseUrl/part/$partNumber',
        method: TransferHttpMethod.put,
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      ),
    );
  }
}

final class _MultipartServer {
  _MultipartServer(this.server, this._failPart, this._partDelay) {
    unawaited(_serve());
  }

  static Future<_MultipartServer> start({
    int? failPart,
    Duration? partDelay,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _MultipartServer(server, failPart, partDelay);
  }

  final HttpServer server;
  final int? _failPart;
  final Duration? _partDelay;
  final Map<int, List<int>> _uploaded = <int, List<int>>{};
  int _active = 0;
  int maximumActive = 0;

  String get url => 'http://${server.address.address}:${server.port}';
  List<List<int>> get uploaded {
    final partNumbers = _uploaded.keys.toList()..sort();
    return partNumbers
        .map((partNumber) => _uploaded[partNumber]!)
        .toList(growable: false);
  }

  Future<void> close() => server.close(force: true);

  Future<void> _serve() async {
    try {
      await for (final request in server) {
        _active++;
        if (_active > maximumActive) {
          maximumActive = _active;
        }
        final partNumber = int.parse(request.uri.pathSegments.last);
        final body = await request.toList();
        if (_partDelay != null) {
          await Future<void>.delayed(_partDelay);
        }
        if (partNumber == _failPart) {
          request.response.statusCode = HttpStatus.serviceUnavailable;
          await request.response.close();
        } else {
          _uploaded[partNumber] = body.expand((chunk) => chunk).toList();
          request.response.headers.set('etag', '"part-$partNumber"');
          await request.response.close();
        }
        _active--;
      }
    } on HttpException {
      // Test teardown may abort active requests.
    }
  }
}
