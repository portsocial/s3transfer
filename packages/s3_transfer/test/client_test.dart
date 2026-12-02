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
  ) {
    unawaited(_serve());
  }

  static Future<_ClientServer> start({
    List<int>? download,
    int statusCode = HttpStatus.ok,
    int? downloadContentLength,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _ClientServer(server, download, statusCode, downloadContentLength);
  }

  final HttpServer server;
  final List<int>? _download;
  final int _statusCode;
  final int? _downloadContentLength;
  final List<List<int>> uploads = [];

  String get url => 'http://${server.address.address}:${server.port}';

  Future<void> close() => server.close(force: true);

  Future<void> _serve() async {
    try {
      await for (final request in server) {
        final body = await request.toList();
        if (request.method == 'PUT') {
          uploads.add(body.expand((chunk) => chunk).toList());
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
      }
    } on HttpException {
      // Client cancellation can close an in-progress request.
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
