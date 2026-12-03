import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:s3_transfer/s3_transfer.dart';
import 'package:test/test.dart';

void main() {
  group('DartHttpTransferTransport', () {
    test('PUT preserves the opaque URL and required headers', () async {
      final server = await _TestServer.start();
      addTearDown(server.close);
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        requestTimeout: const Duration(seconds: 5),
      );
      addTearDown(transport.close);
      final path = '/object/a%2Fb?X-Amz-Signature=a%2Bb';
      var progress = 0;

      final response = await transport.put(
        PresignedTransferRequest(
          url: '${server.url}$path',
          method: TransferHttpMethod.put,
          headers: const {'x-amz-meta-owner': 'application'},
          expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          contentLength: 6,
        ),
        TransferSource.bytes(Uint8List.fromList(utf8.encode('abcdef'))),
        onProgress: (bytes) => progress = bytes,
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(response.etag, '"etag"');
      expect(server.requests.single.path, '/object/a%2Fb');
      expect(server.requests.single.rawPath, path.split('?').first);
      expect(server.requests.single.query, 'X-Amz-Signature=a%2Bb');
      expect(server.requests.single.headers['x-amz-meta-owner'], 'application');
      expect(server.requests.single.body, utf8.encode('abcdef'));
      expect(progress, 6);
    });

    test('GET streams exact response bytes and progress', () async {
      final server = await _TestServer.start(
        getBody: Uint8List.fromList(utf8.encode('download')),
      );
      addTearDown(server.close);
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
      );
      addTearDown(transport.close);
      var progress = 0;

      final response = await transport.get(
        PresignedTransferRequest(
          url: '${server.url}/download',
          method: TransferHttpMethod.get,
          expiresAt: DateTime.now().add(const Duration(minutes: 1)),
        ),
        onProgress: (bytes) => progress = bytes,
      );
      final bytes = await response.body.toBytes();

      expect(bytes, utf8.encode('download'));
      expect(progress, 8);
    });

    test('GET timeout aborts a stalled response body', () async {
      final server = await _TestServer.start(
        getBody: const [1, 2, 3],
        getDelay: const Duration(seconds: 2),
      );
      addTearDown(server.close);
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        requestTimeout: const Duration(milliseconds: 500),
      );
      addTearDown(transport.close);

      final response = await transport.get(
        PresignedTransferRequest(
          url: '${server.url}/slow-download',
          method: TransferHttpMethod.get,
          expiresAt: DateTime.now().add(const Duration(minutes: 1)),
        ),
      );
      await expectLater(
        response.body.toList(),
        throwsA(isA<S3TransferTransportException>()),
      );
    });

    test('PUT timeout aborts the upload', () async {
      final source = StreamController<List<int>>();
      final server = await _TestServer.start();
      addTearDown(server.close);
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        requestTimeout: const Duration(milliseconds: 50),
      );
      addTearDown(transport.close);

      source.add([1, 2]);
      final future = transport.put(
        PresignedTransferRequest(
          url: '${server.url}/slow-upload',
          method: TransferHttpMethod.put,
          expiresAt: DateTime.now().add(const Duration(minutes: 1)),
        ),
        TransferSource.stream(source.stream),
      );
      await expectLater(future, throwsA(isA<S3TransferTransportException>()));
      unawaited(source.close());
    });

    test('tracks unknown-length uploads and ranged source bytes', () async {
      final server = await _TestServer.start();
      addTearDown(server.close);
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
      );
      addTearDown(transport.close);

      final ranged = await transport.put(
        PresignedTransferRequest(
          url: '${server.url}/range',
          method: TransferHttpMethod.put,
          expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          contentLength: 4,
        ),
        TransferSource.bytes(Uint8List.fromList([0, 1, 2, 3, 4, 5])),
        start: 2,
      );
      final unknown = await transport.put(
        PresignedTransferRequest(
          url: '${server.url}/unknown',
          method: TransferHttpMethod.put,
          expiresAt: DateTime.now().add(const Duration(minutes: 1)),
        ),
        TransferSource.stream(
          Stream<List<int>>.fromIterable([
            [1],
            [2, 3],
          ]),
        ),
      );

      expect(ranged.networkBytes, 4);
      expect(unknown.networkBytes, 3);
    });

    test('does not follow redirects', () async {
      final server = await _TestServer.start(redirectTarget: '/redirected');
      addTearDown(server.close);
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
      );
      addTearDown(transport.close);

      await expectLater(
        transport.get(
          PresignedTransferRequest(
            url: '${server.url}/redirect',
            method: TransferHttpMethod.get,
            expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          ),
        ),
        throwsA(
          isA<S3TransferTransportException>().having(
            (error) => error.statusCode,
            'statusCode',
            HttpStatus.found,
          ),
        ),
      );
      expect(
        server.requests.where((request) => request.path == '/redirected'),
        isEmpty,
      );
    });

    test('requires explicit loopback opt-in for HTTP', () async {
      final server = await _TestServer.start();
      addTearDown(server.close);
      final transport = DartHttpTransferTransport();
      addTearDown(transport.close);

      await expectLater(
        transport.get(
          PresignedTransferRequest(
            url: '${server.url}/object',
            method: TransferHttpMethod.get,
            expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          ),
        ),
        throwsA(isA<S3TransferConfigurationException>()),
      );
    });

    test('rejects unsafe signed headers', () async {
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
      );
      addTearDown(transport.close);

      await expectLater(
        transport.get(
          PresignedTransferRequest(
            url: 'http://127.0.0.1:1/object',
            method: TransferHttpMethod.get,
            headers: const {'Authorization': 'credential'},
            expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          ),
        ),
        throwsA(isA<S3TransferConfigurationException>()),
      );
    });

    test('malformed URL errors do not expose the capability', () async {
      final transport = DartHttpTransferTransport();
      addTearDown(transport.close);
      const capability =
          'https://storage.example/object%ZZ?X-Amz-Signature=secret';

      try {
        await transport.get(
          PresignedTransferRequest(
            url: capability,
            method: TransferHttpMethod.get,
            expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          ),
        );
        fail('transport accepted malformed URL');
      } on S3TransferException catch (error) {
        expect(error.toString(), isNot(contains('X-Amz-Signature')));
        expect(error.toString(), isNot(contains(capability)));
      }
    });

    test('network failures retain only sanitized diagnostic causes', () async {
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
      );
      addTearDown(transport.close);
      const capability = 'http://127.0.0.1:1/object?X-Amz-Signature=secret';

      try {
        await transport.get(
          PresignedTransferRequest(
            url: capability,
            method: TransferHttpMethod.get,
            expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          ),
        );
        fail('transport unexpectedly connected');
      } on S3TransferTransportException catch (error) {
        expect(error.cause, isA<String>());
        expect(error.cause.toString(), isNot(contains('X-Amz-Signature')));
        expect(error.toString(), isNot(contains('secret')));
      }
    });

    test('parses standard Retry-After HTTP dates', () async {
      final retryAt = DateTime.now().toUtc().add(const Duration(seconds: 2));
      final server = await _TestServer.start(
        statusCode: HttpStatus.tooManyRequests,
        retryAfter: _httpDate(retryAt),
      );
      addTearDown(server.close);
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
      );
      addTearDown(transport.close);

      try {
        await transport.get(
          PresignedTransferRequest(
            url: '${server.url}/retry-date',
            method: TransferHttpMethod.get,
            expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          ),
        );
        fail('transport accepted 429');
      } on S3TransferTransportException catch (error) {
        expect(error.retryAfter, isNotNull);
        expect(error.retryAfter!.inMilliseconds, greaterThan(0));
        expect(error.retryAfter!.inSeconds, lessThanOrEqualTo(3));
      }
    });

    test('source preflight failures are sanitized', () async {
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
      );
      addTearDown(transport.close);
      try {
        await transport.put(
          PresignedTransferRequest(
            url: 'http://127.0.0.1:1/object?signature=secret',
            method: TransferHttpMethod.put,
            expiresAt: DateTime.now().add(const Duration(minutes: 1)),
          ),
          ThrowingTransferSource(),
        );
        fail('source unexpectedly opened');
      } on S3TransferSourceException catch (error) {
        expect(error.toString(), isNot(contains('secret source failure')));
        expect(error.cause, isA<String>());
      }
    });

    test('cancel stops an in-progress stream', () async {
      final controller = StreamController<List<int>>();
      final token = TransferCancellationToken();
      final server = await _TestServer.start();
      addTearDown(server.close);
      final transport = DartHttpTransferTransport(
        policy: const TransferEndpointPolicy(allowInsecureLoopback: true),
        requestTimeout: const Duration(seconds: 5),
      );
      addTearDown(transport.close);

      final future = transport.put(
        PresignedTransferRequest(
          url: '${server.url}/cancel',
          method: TransferHttpMethod.put,
          expiresAt: DateTime.now().add(const Duration(minutes: 1)),
        ),
        TransferSource.stream(controller.stream),
        cancellationToken: token,
      );
      controller.add([1, 2]);
      token.cancel();

      try {
        await future.timeout(const Duration(seconds: 2));
        fail('transfer did not report cancellation');
      } on S3TransferCancelledException {
        // Expected.
      } on TimeoutException {
        fail('transfer cancellation future hung');
      }
      unawaited(controller.close());
    });
  });
}

final class _TestServer {
  _TestServer(
    this.server,
    this._redirectTarget,
    this._getBody,
    this._getDelay,
    this._statusCode,
    this._retryAfter,
  ) {
    unawaited(_serve());
  }

  static Future<_TestServer> start({
    String? redirectTarget,
    List<int>? getBody,
    Duration? getDelay,
    int statusCode = HttpStatus.ok,
    String? retryAfter,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _TestServer(
      server,
      redirectTarget,
      getBody,
      getDelay,
      statusCode,
      retryAfter,
    );
  }

  final HttpServer server;
  final String? _redirectTarget;
  final List<int>? _getBody;
  final Duration? _getDelay;
  final int _statusCode;
  final String? _retryAfter;
  final List<_ReceivedRequest> requests = [];

  String get url => 'http://${server.address.address}:${server.port}';

  Future<void> close() => server.close(force: true);

  Future<void> _serve() async {
    try {
      await for (final request in server) {
        if (_redirectTarget != null && request.uri.path == '/redirect') {
          request.response
            ..statusCode = HttpStatus.found
            ..headers.set(HttpHeaders.locationHeader, _redirectTarget)
            ..close();
          continue;
        }
        final body = await request.toList();
        final headerValues = <String, String?>{};
        request.headers.forEach((name, values) {
          headerValues[name] = values.join(',');
        });
        requests.add(
          _ReceivedRequest(
            path: request.uri.path,
            rawPath: request.uri.toString().split('?').first,
            query: request.uri.query,
            headers: headerValues,
            body: body.expand((chunk) => chunk).toList(),
          ),
        );
        request.response.headers.set('etag', '"etag"');
        request.response.statusCode = _statusCode;
        if (_retryAfter != null) {
          request.response.headers.set('Retry-After', _retryAfter);
        }
        if (_getBody != null && request.method == 'GET') {
          await request.response.flush();
          if (_getDelay != null) {
            request.response.add(_getBody.take(1).toList());
            await request.response.flush();
            await Future<void>.delayed(_getDelay);
            request.response.add(_getBody.skip(1).toList());
          } else {
            request.response.add(_getBody);
          }
        }
        await request.response.close();
      }
    } on HttpException {
      // The client may abort while the server is reading or writing.
    }
  }
}

String _httpDate(DateTime value) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final utc = value.toUtc();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${weekdays[utc.weekday - 1]}, ${two(utc.day)} '
      '${months[utc.month - 1]} ${utc.year} ${two(utc.hour)}:'
      '${two(utc.minute)}:${two(utc.second)} GMT';
}

final class _ReceivedRequest {
  const _ReceivedRequest({
    required this.path,
    required this.rawPath,
    required this.query,
    required this.headers,
    required this.body,
  });

  final String path;
  final String rawPath;
  final String query;
  final Map<String, String?> headers;
  final List<int> body;
}

extension on Stream<List<int>> {
  Future<Uint8List> toBytes() async {
    final data = <int>[];
    await for (final chunk in this) {
      data.addAll(chunk);
    }
    return Uint8List.fromList(data);
  }
}

final class ThrowingTransferSource extends TransferSource {
  @override
  String? get contentType => null;

  @override
  bool get isReplayable => true;

  @override
  int? get length => 1;

  @override
  String? get name => null;

  @override
  Stream<List<int>> open({int start = 0, int? length}) {
    throw StateError('secret source failure');
  }
}
