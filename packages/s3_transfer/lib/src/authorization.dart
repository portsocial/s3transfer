import 'package:meta/meta.dart';

enum TransferHttpMethod { get, put }

@immutable
final class PresignedTransferRequest {
  const PresignedTransferRequest({
    required this.url,
    required this.method,
    required this.expiresAt,
    this.headers = const <String, String>{},
    this.contentLength,
  });

  final String url;
  final TransferHttpMethod method;
  final DateTime expiresAt;
  final Map<String, String> headers;
  final int? contentLength;
}

@immutable
final class TransferEndpointPolicy {
  const TransferEndpointPolicy({this.allowInsecureLoopback = false});

  final bool allowInsecureLoopback;
}
