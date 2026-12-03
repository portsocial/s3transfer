import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import 'authorization.dart';
import 'cancellation.dart';
import 'errors.dart';
import 'source.dart';

typedef TransferByteCallback = void Function(int bytes);

@immutable
final class TransferPutResponse {
  const TransferPutResponse({
    required this.statusCode,
    required this.networkBytes,
    required this.successfulBytes,
    required this.headers,
    this.etag,
  });

  final int statusCode;
  final int networkBytes;
  final int successfulBytes;
  final Map<String, String> headers;
  final String? etag;
}

@immutable
final class TransferGetResponse {
  const TransferGetResponse({
    required this.statusCode,
    required this.body,
    required this.headers,
    this.contentLength,
  });

  final int statusCode;
  final Stream<List<int>> body;
  final Map<String, String> headers;
  final int? contentLength;
}

abstract interface class TransferTransport {
  Future<TransferPutResponse> put(
    PresignedTransferRequest request,
    TransferSource source, {
    int start = 0,
    int? length,
    TransferByteCallback? onProgress,
    TransferCancellationToken? cancellationToken,
  });

  Future<TransferGetResponse> get(
    PresignedTransferRequest request, {
    TransferByteCallback? onProgress,
    TransferCancellationToken? cancellationToken,
  });

  void close();
}

final class DartHttpTransferTransport implements TransferTransport {
  DartHttpTransferTransport({
    http.Client? client,
    this.policy = const TransferEndpointPolicy(),
    this.requestTimeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final TransferEndpointPolicy policy;
  final Duration requestTimeout;

  bool _closed = false;

  @override
  Future<TransferPutResponse> put(
    PresignedTransferRequest request,
    TransferSource source, {
    int start = 0,
    int? length,
    TransferByteCallback? onProgress,
    TransferCancellationToken? cancellationToken,
  }) async {
    _ensureOpen();
    final uri = _validateRequest(request, TransferHttpMethod.put);
    late final int? expectedLength;
    late final Stream<List<int>> sourceStream;
    try {
      expectedLength = _selectedLength(source, start, length, request);
      sourceStream = source.open(start: start, length: length);
    } catch (error, stackTrace) {
      if (error is S3TransferException) {
        rethrow;
      }
      throw S3TransferSourceException(
        'could not open transfer source',
        cause: error.runtimeType.toString(),
        stackTrace: stackTrace,
      );
    }
    final deadline = _RequestDeadline(requestTimeout, cancellationToken);
    var networkBytes = 0;
    try {
      final outgoing =
          http.AbortableStreamedRequest(
              'PUT',
              uri,
              abortTrigger: deadline.abortTrigger,
            )
            ..followRedirects = false
            ..maxRedirects = 0;
      _addHeaders(outgoing, request.headers);
      if (expectedLength != null) {
        outgoing.contentLength = expectedLength;
      }
      final stream = _trackProgress(
        makeCancellableStream(sourceStream, cancellationToken),
        (bytes) {
          networkBytes = bytes;
          onProgress?.call(bytes);
        },
        deadline,
        finishOnDone: false,
      );
      final bodyCompletion = outgoing.sink
          .addStream(stream)
          .then((_) => outgoing.sink.close());
      unawaited(
        bodyCompletion.then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      );
      final response = await _client.send(outgoing).timeout(requestTimeout);
      await bodyCompletion;
      final statusCode = response.statusCode;
      final headers = Map<String, String>.from(response.headers);
      await response.stream.drain<void>();
      _requireSuccess(statusCode, headers);
      return TransferPutResponse(
        statusCode: statusCode,
        networkBytes: networkBytes,
        successfulBytes: networkBytes,
        headers: headers,
        etag: headers['etag'],
      );
    } on S3TransferException {
      deadline.finish();
      rethrow;
    } catch (error, stackTrace) {
      throw _mapTransportError(error, stackTrace, deadline);
    } finally {
      deadline.finish();
    }
  }

  @override
  Future<TransferGetResponse> get(
    PresignedTransferRequest request, {
    TransferByteCallback? onProgress,
    TransferCancellationToken? cancellationToken,
  }) async {
    _ensureOpen();
    final uri = _validateRequest(request, TransferHttpMethod.get);
    final deadline = _RequestDeadline(requestTimeout, cancellationToken);
    try {
      final outgoing =
          http.AbortableRequest('GET', uri, abortTrigger: deadline.abortTrigger)
            ..followRedirects = false
            ..maxRedirects = 0;
      _addHeaders(outgoing, request.headers);
      final response = await _client.send(outgoing).timeout(requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await _trackProgress(response.stream, null, deadline).drain<void>();
        _requireSuccess(response.statusCode, response.headers);
      }
      return TransferGetResponse(
        statusCode: response.statusCode,
        body: _trackProgress(
          makeCancellableStream(response.stream, cancellationToken),
          onProgress,
          deadline,
        ),
        headers: Map<String, String>.from(response.headers),
        contentLength: response.contentLength,
      );
    } on S3TransferException {
      deadline.finish();
      rethrow;
    } catch (error, stackTrace) {
      deadline.finish();
      throw _mapTransportError(error, stackTrace, deadline);
    }
  }

  @override
  void close() {
    if (_closed) {
      return;
    }
    _closed = true;
    _client.close();
  }

  Uri _validateRequest(
    PresignedTransferRequest request,
    TransferHttpMethod expectedMethod,
  ) {
    if (request.method != expectedMethod) {
      throw const S3TransferConfigurationException(
        'presigned method does not match operation',
      );
    }
    if (!request.expiresAt.isAfter(DateTime.now())) {
      throw const S3TransferAuthorizationException(
        'presigned capability has expired',
      );
    }
    Uri uri;
    try {
      uri = Uri.parse(request.url);
    } on FormatException {
      throw const S3TransferConfigurationException(
        'presigned URL is malformed',
      );
    }
    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        request.url.contains('#')) {
      throw const S3TransferConfigurationException(
        'presigned URL is not an absolute safe endpoint',
      );
    }
    switch (uri.scheme) {
      case 'https':
        break;
      case 'http':
        if (!policy.allowInsecureLoopback || !_isLoopbackHost(uri.host)) {
          throw const S3TransferConfigurationException(
            'HTTP is limited to explicitly enabled loopback tests',
          );
        }
      default:
        throw const S3TransferConfigurationException(
          'presigned URL must use HTTPS',
        );
    }
    if (request.contentLength != null && request.contentLength! < 0) {
      throw const S3TransferConfigurationException(
        'content length must not be negative',
      );
    }
    final seen = <String>{};
    for (final entry in request.headers.entries) {
      final name = entry.key.toLowerCase();
      if (!RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$").hasMatch(entry.key) ||
          !_validHeaderValue(entry.value) ||
          _forbiddenHeaders.contains(name) ||
          !seen.add(name)) {
        throw const S3TransferConfigurationException(
          'presigned headers contain an unsafe field',
        );
      }
    }
    return uri;
  }

  void _addHeaders(http.BaseRequest request, Map<String, String> headers) {
    for (final entry in headers.entries) {
      request.headers[entry.key] = entry.value;
    }
  }

  Stream<List<int>> _trackProgress(
    Stream<List<int>> source,
    TransferByteCallback? onProgress,
    _RequestDeadline deadline, {
    bool finishOnDone = true,
  }) async* {
    var count = 0;
    try {
      await for (final chunk in source) {
        count += chunk.length;
        onProgress?.call(count);
        yield chunk;
      }
      if (finishOnDone) {
        deadline.finish();
      }
    } catch (error, stackTrace) {
      if (!finishOnDone &&
          !deadline.expired &&
          error is! S3TransferException &&
          error is! http.RequestAbortedException) {
        Error.throwWithStackTrace(
          S3TransferSourceException(
            'could not read transfer source',
            cause: error.runtimeType.toString(),
            stackTrace: stackTrace,
          ),
          stackTrace,
        );
      }
      Error.throwWithStackTrace(
        _mapTransportError(error, stackTrace, deadline),
        stackTrace,
      );
    } finally {
      if (finishOnDone) {
        deadline.finish();
      }
    }
  }

  void _requireSuccess(int statusCode, Map<String, String> headers) {
    if (statusCode >= 200 && statusCode < 300) {
      return;
    }
    throw S3TransferTransportException(
      'presigned request returned HTTP $statusCode',
      statusCode: statusCode,
      retryAfter: _parseRetryAfter(headers['retry-after']),
    );
  }

  Duration? _parseRetryAfter(String? value) {
    if (value == null) {
      return null;
    }
    final seconds = int.tryParse(value);
    if (seconds != null) {
      return Duration(seconds: seconds < 0 ? 0 : seconds);
    }
    final date = _parseHttpDate(value);
    if (date == null) {
      return null;
    }
    final remaining = date.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  DateTime? _parseHttpDate(String value) {
    final match = RegExp(
      r'^[A-Za-z]{3}, (\d{2}) ([A-Za-z]{3}) (\d{4}) '
      r'(\d{2}):(\d{2}):(\d{2}) GMT$',
    ).firstMatch(value);
    if (match == null) {
      return DateTime.tryParse(value);
    }
    const months = <String, int>{
      'Jan': 1,
      'Feb': 2,
      'Mar': 3,
      'Apr': 4,
      'May': 5,
      'Jun': 6,
      'Jul': 7,
      'Aug': 8,
      'Sep': 9,
      'Oct': 10,
      'Nov': 11,
      'Dec': 12,
    };
    final month = months[match.group(2)];
    if (month == null) {
      return null;
    }
    return DateTime.utc(
      int.parse(match.group(3)!),
      month,
      int.parse(match.group(1)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('transport is closed');
    }
  }

  S3TransferException _mapTransportError(
    Object error,
    StackTrace stackTrace,
    _RequestDeadline deadline,
  ) {
    if (error is S3TransferException) {
      return error;
    }
    if (deadline.expired) {
      return S3TransferTransportException(
        'presigned request timed out',
        cause: error.runtimeType.toString(),
        stackTrace: stackTrace,
      );
    }
    if (error is http.RequestAbortedException) {
      return const S3TransferCancelledException();
    }
    if (error is TimeoutException) {
      return S3TransferTransportException(
        'presigned request timed out',
        cause: error.runtimeType.toString(),
        stackTrace: stackTrace,
      );
    }
    return S3TransferTransportException(
      'presigned request failed',
      cause: error.runtimeType.toString(),
      stackTrace: stackTrace,
    );
  }

  int? _selectedLength(
    TransferSource source,
    int start,
    int? rangeLength,
    PresignedTransferRequest request,
  ) {
    int? actualLength;
    if (rangeLength != null) {
      actualLength = rangeLength;
    } else if (source.length case final sourceLength?) {
      if (start > sourceLength) {
        throw RangeError.range(start, 0, sourceLength, 'start');
      }
      actualLength = sourceLength - start;
    }
    if (request.contentLength != null &&
        actualLength != null &&
        request.contentLength != actualLength) {
      throw const S3TransferConfigurationException(
        'presigned content length does not match the selected source range',
      );
    }
    return actualLength ?? request.contentLength;
  }
}

final class _RequestDeadline {
  _RequestDeadline(Duration duration, TransferCancellationToken? token)
    : _token = token {
    _timer = Timer(duration, () {
      expired = true;
      _complete();
    });
    if (token != null) {
      _cancellationListener = _complete;
      token.addListener(_cancellationListener!);
    }
  }

  final Completer<void> _abort = Completer<void>();
  final TransferCancellationToken? _token;
  void Function()? _cancellationListener;
  late final Timer _timer;
  bool _finished = false;
  bool expired = false;

  Future<void> get abortTrigger => _abort.future;

  void finish() {
    if (_finished) {
      return;
    }
    _finished = true;
    _timer.cancel();
    final listener = _cancellationListener;
    if (_token != null && listener != null) {
      _token.removeListener(listener);
    }
  }

  void _complete() {
    if (!_abort.isCompleted) {
      _abort.complete();
    }
  }
}

bool _isLoopbackHost(String host) {
  return host == 'localhost' ||
      host == '127.0.0.1' ||
      host == '::1' ||
      host == '0:0:0:0:0:0:0:1';
}

bool _validHeaderValue(String value) {
  return value.length <= 8192 &&
      !value.contains('\r') &&
      !value.contains('\n') &&
      !value.contains('\u0000');
}

const _forbiddenHeaders = <String>{
  'authorization',
  'connection',
  'cookie',
  'keep-alive',
  'proxy-authenticate',
  'proxy-authorization',
  'proxy-connection',
  'set-cookie',
  'te',
  'trailer',
  'transfer-encoding',
  'upgrade',
  'x-amz-security-token',
};
