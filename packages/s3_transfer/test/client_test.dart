import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';

void main() {
  group('S3TransferClient direct transfers', () {
    test('uploads bytes and completes a typed handle', () async {
      final server = await _ClientServer.start();
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final states = <TransferState>[];
      var lastProgress = 0;

      final handle = client.upload(
        source: TransferSource.bytes(Uint8List.fromList([1, 2, 3, 4])),
        authorization: _request(server.url, TransferHttpMethod.put, 4),
        objectId: 'object-1',
      );
      handle.states.listen(states.add);
      handle.progress.listen((progress) {
        lastProgress = progress.committedBytes;
      });
      final result = await handle.result;

      expect(result.direction, TransferDirection.upload);
      expect(result.objectId, 'object-1');
      expect(result.bytesTransferred, 4);
      expect(result.etag, '"etag"');
      expect(server.uploads.single, [1, 2, 3, 4]);
      expect(lastProgress, 4);
      expect(states, contains(TransferState.transferring));
      expect(states.last, TransferState.completed);
    });

    test('downloads into and commits the destination', () async {
      final server = await _ClientServer.start(download: [5, 6, 7, 8]);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final destination = TransferDestination.memory();

      final result = await client
          .download(
            authorization: _request(server.url, TransferHttpMethod.get),
            destination: destination,
            objectId: 'object-2',
          )
          .result;

      expect(result.direction, TransferDirection.download);
      expect(result.bytesTransferred, 4);
      expect(destination.bytes, [5, 6, 7, 8]);
      expect(destination.isCommitted, isTrue);
    });

    test(
      'downloads with backend authorization and adopts its identity',
      () async {
        final server = await _ClientServer.start(download: [5, 6, 7, 8]);
        addTearDown(server.close);
        final provider = DownloadOnlyProvider(
          DownloadAuthorization(
            transferId: 'backend-transfer',
            objectId: 'backend-object',
            request: _request(server.url, TransferHttpMethod.get),
          ),
        );
        final client = S3TransferClient(
          authorizationProvider: provider,
          transport: DartHttpTransferTransport(
            policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
          ),
        );
        addTearDown(client.close);
        final destination = TransferDestination.memory();

        final result = await client
            .download(destination: destination, objectId: 'caller-object')
            .result;

        expect(result.transferId, 'backend-transfer');
        expect(result.objectId, 'backend-object');
        expect(provider.lastRequest!.objectId, 'caller-object');
        expect(destination.bytes, [5, 6, 7, 8]);
      },
    );

    test('rejects conflicting backend download encryption', () async {
      final expected = TransferEncryptionAuthorization(
        algorithm: TransferEncryptionAlgorithm.aes256Gcm,
        key: List<int>.filled(32, 1),
        contextId: List<int>.filled(16, 2),
        chunkSize: 4,
      );
      final provider = DownloadOnlyProvider(
        DownloadAuthorization(
          transferId: 'backend-transfer',
          objectId: 'backend-object',
          request: _request(
            'https://storage.example.test/object',
            TransferHttpMethod.get,
          ),
          encryption: TransferEncryptionAuthorization(
            algorithm: expected.algorithm,
            key: List<int>.filled(32, 9),
            contextId: expected.contextId,
            chunkSize: expected.chunkSize,
          ),
        ),
      );
      final client = S3TransferClient(authorizationProvider: provider);
      addTearDown(client.close);

      await expectLater(
        client
            .download(
              destination: TransferDestination.memory(),
              objectId: 'object',
              encryption: expected,
            )
            .result,
        throwsA(
          isA<S3TransferAuthorizationException>().having(
            (error) => error.message,
            'message',
            contains('conflicts'),
          ),
        ),
      );
    });

    test('decrypts downloaded encrypted bytes before commit', () async {
      final plaintext = Uint8List.fromList([1, 2, 3, 4, 5]);
      final key = Uint8List.fromList(List<int>.generate(32, (index) => index));
      final context = Uint8List.fromList(
        List<int>.generate(16, (index) => 16 + index),
      );
      final ciphertext = await encryptBytes(
        plaintext,
        EncryptionOptions(
          key: key,
          contextId: context,
          chunkSize: 4,
          knownLength: BigInt.from(plaintext.length),
        ),
      );
      final server = await _ClientServer.start(download: ciphertext);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final destination = TransferDestination.memory();

      final result = await client
          .download(
            authorization: _request(server.url, TransferHttpMethod.get),
            destination: destination,
            objectId: 'encrypted-download',
            encryption: TransferEncryptionAuthorization(
              algorithm: TransferEncryptionAlgorithm.aes256Gcm,
              key: key,
              contextId: context,
              chunkSize: 4,
            ),
          )
          .result;

      expect(destination.bytes, plaintext);
      expect(result.encrypted, isTrue);
    });

    test(
      'aborts the destination and exposes typed transport failure',
      () async {
        final server = await _ClientServer.start(
          statusCode: HttpStatus.forbidden,
        );
        addTearDown(server.close);
        final client = S3TransferClient(
          transport: DartHttpTransferTransport(
            policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
          ),
        );
        addTearDown(client.close);
        final destination = TransferDestination.memory();
        final handle = client.download(
          authorization: _request(server.url, TransferHttpMethod.get),
          destination: destination,
          objectId: 'forbidden',
        );

        await expectLater(
          handle.result,
          throwsA(
            isA<S3TransferTransportException>().having(
              (error) => error.statusCode,
              'statusCode',
              HttpStatus.forbidden,
            ),
          ),
        );
        expect(handle.state, TransferState.failed);
        expect(destination.isCommitted, isFalse);
        expect(destination.bytes, isEmpty);
      },
    );

    test('cancel transitions a direct transfer to cancelled', () async {
      final controller = StreamController<List<int>>();
      final server = await _ClientServer.start();
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.stream(controller.stream),
        authorization: _request(server.url, TransferHttpMethod.put),
        objectId: 'cancelled',
      );
      controller.add([1, 2]);
      await handle.cancel();

      await expectLater(
        handle.result.timeout(const Duration(seconds: 2)),
        throwsA(isA<S3TransferCancelledException>()),
      );
      expect(handle.state, TransferState.cancelled);
      await (handle as DirectTransferHandle).settled.timeout(
        const Duration(seconds: 2),
      );
      unawaited(controller.close());
    });

    test('client close cancels and settles active handles', () async {
      final source = StreamController<List<int>>();
      final server = await _ClientServer.start();
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      final handle = client.upload(
        source: TransferSource.stream(source.stream),
        authorization: _request(server.url, TransferHttpMethod.put),
        objectId: 'close',
      );
      await Future<void>.delayed(Duration.zero);

      await client.close();

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferCancelledException>()),
      );
      expect(handle.state, TransferState.cancelled);
      unawaited(source.close());
    });

    test('source stream errors stay source typed', () async {
      final source = StreamController<List<int>>();
      final server = await _ClientServer.start();
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.stream(source.stream),
        authorization: _request(server.url, TransferHttpMethod.put),
        objectId: 'source-error',
      );

      source.addError(StateError('secret source error'));
      await expectLater(
        handle.result,
        throwsA(isA<S3TransferSourceException>()),
      );
      unawaited(source.close());
    });

    test('destination failures stay destination typed and abort', () async {
      final server = await _ClientServer.start(download: [1, 2, 3]);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final destination = ThrowingDestination();

      final handle = client.download(
        authorization: _request(server.url, TransferHttpMethod.get),
        destination: destination,
        objectId: 'destination-error',
      );
      await expectLater(
        handle.result,
        throwsA(isA<S3TransferDestinationException>()),
      );
      expect(destination.aborted, isTrue);
    });

    test('cancellation after commit starts resolves as completed', () async {
      final server = await _ClientServer.start(download: [1, 2]);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final destination = DelayedCommitDestination();
      final handle = client.download(
        authorization: _request(server.url, TransferHttpMethod.get),
        destination: destination,
        objectId: 'commit-race',
      );
      await destination.commitStarted.future;

      await handle.cancel();
      destination.allowCommit.complete();

      final result = await handle.result;
      expect(result.bytesTransferred, 2);
      expect(handle.state, TransferState.completed);
      expect(destination.committed, isTrue);
    });

    test('declared download truncation is not committed', () async {
      final server = await _ClientServer.start(
        download: [1, 2],
        downloadContentLength: 10,
      );
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final destination = TransferDestination.memory();
      final handle = client.download(
        authorization: _request(server.url, TransferHttpMethod.get),
        destination: destination,
        objectId: 'truncated',
      );

      await expectLater(handle.result, throwsA(isA<S3TransferException>()));
      expect(destination.isCommitted, isFalse);
      expect(destination.bytes, isEmpty);
    });

    test('retries transient PUT failures for replayable sources', () async {
      final server = await _ClientServer.start(failures: 2);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        options: TransferOptions(
          retryPolicy: const RetryPolicy(
            maxAttempts: 3,
            baseDelay: Duration(milliseconds: 1),
            maxDelay: Duration(milliseconds: 2),
            jitterRatio: 0,
          ),
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List.fromList([1, 2, 3])),
        authorization: _request(server.url, TransferHttpMethod.put, 3),
        objectId: 'retry',
      );
      var retryCount = 0;
      handle.progress.listen((progress) {
        retryCount = progress.retryCount;
      });
      final result = await handle.result;

      expect(result.bytesTransferred, 3);
      expect(server.putRequests, 3);
      expect(server.uploads.last, [1, 2, 3]);
      expect(retryCount, 2);
    });

    test('does not replay a one-shot source', () async {
      final server = await _ClientServer.start(failures: 1);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        options: TransferOptions(
          retryPolicy: const RetryPolicy(
            maxAttempts: 3,
            baseDelay: Duration(milliseconds: 1),
            maxDelay: Duration(milliseconds: 2),
            jitterRatio: 0,
          ),
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.stream(
          Stream<List<int>>.value([1, 2, 3]),
          length: 3,
        ),
        authorization: _request(server.url, TransferHttpMethod.put, 3),
        objectId: 'one-shot',
      );

      await expectLater(
        handle.result,
        throwsA(isA<S3TransferTransportException>()),
      );
      expect(server.putRequests, 1);
    });

    test('does not allow pause on a one-shot source', () async {
      final server = await _ClientServer.start();
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final source = StreamController<List<int>>();
      final handle = client.upload(
        source: TransferSource.stream(source.stream),
        authorization: _request(server.url, TransferHttpMethod.put),
        objectId: 'one-shot-pause',
      );

      await expectLater(handle.pause(), throwsA(isA<UnsupportedError>()));
      await handle.cancel();
      await expectLater(
        handle.result,
        throwsA(isA<S3TransferCancelledException>()),
      );
      unawaited(source.close());
    });

    test('holds request permit until download body completes', () async {
      final transport = CountingGetTransport();
      final client = S3TransferClient(
        transport: transport,
        options: const TransferOptions(
          maxConcurrentTransfers: 2,
          maxConcurrentRequests: 1,
        ),
      );
      addTearDown(client.close);
      final firstDestination = BlockingDestination();
      final first = client.download(
        authorization: _request('http://unused.test', TransferHttpMethod.get),
        destination: firstDestination,
        objectId: 'first-download',
      );
      await firstDestination.addStarted.future;
      final second = client.download(
        authorization: _request('http://unused.test', TransferHttpMethod.get),
        destination: TransferDestination.memory(),
        objectId: 'second-download',
      );
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(transport.getCalls, 1);
      firstDestination.allowAdd.complete();
      await Future.wait([first.result, second.result]);
      expect(transport.getCalls, 2);
    });

    test('pause and resume restarts replayable work', () async {
      final server = await _ClientServer.start(delayFirstPut: true);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        options: const TransferOptions(maxConcurrentTransfers: 1),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List.fromList([1, 2, 3])),
        authorization: _request(server.url, TransferHttpMethod.put, 3),
        objectId: 'pause',
      );
      await server.firstPutStarted.future;
      await handle.pause();
      await handle.states.firstWhere((state) => state == TransferState.paused);
      await handle.resume();

      final result = await handle.result;
      expect(result.bytesTransferred, 3);
      expect(server.putRequests, greaterThanOrEqualTo(2));
      expect(handle.state, TransferState.completed);
    });

    test('immediate pause and resume resets the attempt token', () async {
      final server = await _ClientServer.start(delayFirstPut: true);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
      );
      addTearDown(client.close);
      final handle = client.upload(
        source: TransferSource.bytes(Uint8List.fromList([1, 2, 3])),
        authorization: _request(server.url, TransferHttpMethod.put, 3),
        objectId: 'fast-pause',
      );
      await server.firstPutStarted.future;

      await handle.pause();
      await handle.resume();
      final result = await handle.result;

      expect(result.bytesTransferred, 3);
      expect(handle.state, TransferState.completed);
    });

    test('high-priority work overtakes queued low priority', () async {
      final server = await _ClientServer.start(blockFirstPut: true);
      addTearDown(server.close);
      final client = S3TransferClient(
        transport: DartHttpTransferTransport(
          policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        ),
        options: const TransferOptions(
          maxConcurrentTransfers: 1,
          maxConcurrentRequests: 4,
        ),
      );
      addTearDown(client.close);
      final first = client.upload(
        source: TransferSource.bytes(Uint8List.fromList([0])),
        authorization: _request(server.url, TransferHttpMethod.put, 1),
        objectId: 'first',
      );
      await server.firstPutStarted.future;
      final low = client.upload(
        source: TransferSource.bytes(Uint8List.fromList([1])),
        authorization: _request(server.url, TransferHttpMethod.put, 1),
        objectId: 'low',
        priority: TransferPriority.low,
      );
      final high = client.upload(
        source: TransferSource.bytes(Uint8List.fromList([2])),
        authorization: _request(server.url, TransferHttpMethod.put, 1),
        objectId: 'high',
        priority: TransferPriority.high,
      );
      server.releaseFirstPut.complete();
      await Future.wait([first.result, high.result, low.result]);

      expect(
        server.uploads.map((body) => body.single).toList(),
        orderedEquals([0, 2, 1]),
      );
    });
  });
}

PresignedTransferRequest _request(
  String baseUrl,
  TransferHttpMethod method, [
  int? length,
]) {
  return PresignedTransferRequest(
    url: '$baseUrl/object',
    method: method,
    contentLength: length,
    expiresAt: DateTime.now().add(const Duration(minutes: 1)),
  );
}

final class _ClientServer {
  _ClientServer(
    this.server,
    this._download,
    this._statusCode,
    this._downloadContentLength,
    this._failures,
    this._delayFirstPut,
    this._blockFirstPut,
  ) {
    unawaited(_serve());
  }

  static Future<_ClientServer> start({
    List<int>? download,
    int statusCode = HttpStatus.ok,
    int? downloadContentLength,
    int failures = 0,
    bool delayFirstPut = false,
    bool blockFirstPut = false,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _ClientServer(
      server,
      download,
      statusCode,
      downloadContentLength,
      failures,
      delayFirstPut,
      blockFirstPut,
    );
  }

  final HttpServer server;
  final List<int>? _download;
  final int _statusCode;
  final int? _downloadContentLength;
  int _failures;
  final bool _delayFirstPut;
  final bool _blockFirstPut;
  final Completer<void> firstPutStarted = Completer<void>();
  final Completer<void> releaseFirstPut = Completer<void>();
  final List<List<int>> uploads = [];
  int putRequests = 0;

  String get url => 'http://${server.address.address}:${server.port}';

  Future<void> close() => server.close(force: true);

  Future<void> _serve() async {
    try {
      await for (final request in server) {
        unawaited(_handleRequest(request));
      }
    } on HttpException {
      // Client cancellation can close an in-progress request.
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final body = await request.toList();
      if (request.method == 'PUT') {
        putRequests++;
        uploads.add(body.expand((chunk) => chunk).toList());
        if (!firstPutStarted.isCompleted) {
          firstPutStarted.complete();
          if (_blockFirstPut) {
            await releaseFirstPut.future;
          }
          if (_delayFirstPut) {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
      }
      if (_failures > 0) {
        _failures--;
        request.response
          ..statusCode = HttpStatus.serviceUnavailable
          ..headers.set(HttpHeaders.retryAfterHeader, '0');
        await request.response.close();
        return;
      }
      request.response.statusCode = _statusCode;
      request.response.headers.set('etag', '"etag"');
      if (request.method == 'GET' && _downloadContentLength != null) {
        request.response.contentLength = _downloadContentLength;
      }
      if (request.method == 'GET' &&
          _download != null &&
          _statusCode >= 200 &&
          _statusCode < 300) {
        request.response.add(_download);
      }
      await request.response.close();
    } on HttpException {
      // Client pause/cancel can close an in-progress request.
    }
  }
}

final class ThrowingDestination extends TransferDestination {
  bool aborted = false;

  @override
  Future<TransferSink> open() async => _ThrowingSink(this);
}

final class _ThrowingSink implements TransferSink {
  _ThrowingSink(this.destination);

  final ThrowingDestination destination;

  @override
  Future<void> add(List<int> bytes) async {
    throw StateError('secret destination write');
  }

  @override
  Future<void> abort() async {
    destination.aborted = true;
  }

  @override
  Future<void> commit() async {}
}

final class DelayedCommitDestination extends TransferDestination {
  final Completer<void> commitStarted = Completer<void>();
  final Completer<void> allowCommit = Completer<void>();
  bool committed = false;
  final List<int> bytes = [];

  @override
  Future<TransferSink> open() async => _DelayedCommitSink(this);
}

final class _DelayedCommitSink implements TransferSink {
  _DelayedCommitSink(this.destination);

  final DelayedCommitDestination destination;

  @override
  Future<void> add(List<int> bytes) async {
    destination.bytes.addAll(bytes);
  }

  @override
  Future<void> abort() async {}

  @override
  Future<void> commit() async {
    if (!destination.commitStarted.isCompleted) {
      destination.commitStarted.complete();
    }
    await destination.allowCommit.future;
    destination.committed = true;
  }
}

final class CountingGetTransport implements TransferTransport {
  int getCalls = 0;

  @override
  Future<TransferGetResponse> get(
    PresignedTransferRequest request, {
    TransferByteCallback? onProgress,
    TransferCancellationToken? cancellationToken,
  }) async {
    getCalls++;
    onProgress?.call(1);
    return TransferGetResponse(
      statusCode: HttpStatus.ok,
      body: Stream<List<int>>.value([1]),
      headers: const {'etag': '"etag"'},
      contentLength: 1,
    );
  }

  @override
  Future<TransferPutResponse> put(
    PresignedTransferRequest request,
    TransferSource source, {
    int start = 0,
    int? length,
    TransferByteCallback? onProgress,
    TransferCancellationToken? cancellationToken,
  }) {
    throw UnsupportedError('PUT not used');
  }

  @override
  void close() {}
}

final class BlockingDestination extends TransferDestination {
  final Completer<void> addStarted = Completer<void>();
  final Completer<void> allowAdd = Completer<void>();

  @override
  Future<TransferSink> open() async => _BlockingSink(this);
}

final class _BlockingSink implements TransferSink {
  _BlockingSink(this.destination);

  final BlockingDestination destination;

  @override
  Future<void> add(List<int> bytes) async {
    if (!destination.addStarted.isCompleted) {
      destination.addStarted.complete();
    }
    await destination.allowAdd.future;
  }

  @override
  Future<void> abort() async {}

  @override
  Future<void> commit() async {}
}

final class DownloadOnlyProvider
    implements
        TransferAuthorizationProvider,
        TransferDownloadAuthorizationProvider {
  DownloadOnlyProvider(this.authorization);

  final DownloadAuthorization authorization;
  DownloadAuthorizationRequest? lastRequest;

  @override
  Future<DownloadAuthorization> authorizeDownload(
    DownloadAuthorizationRequest request,
  ) async {
    lastRequest = request;
    return authorization;
  }

  @override
  Future<void> abortMultipart(AbortMultipartRequest request) =>
      throw UnimplementedError();

  @override
  Future<MultipartCompletion> completeMultipart(
    MultipartCompleteRequest request,
  ) => throw UnimplementedError();

  @override
  Future<UploadInitialization> initializeUpload(
    UploadAuthorizationRequest request,
  ) => throw UnimplementedError();

  @override
  Future<List<UploadedTransferPart>> listParts(ListPartsRequest request) =>
      throw UnimplementedError();

  @override
  Future<List<PresignedUploadPart>> presignParts(PresignPartsRequest request) =>
      throw UnimplementedError();
}
