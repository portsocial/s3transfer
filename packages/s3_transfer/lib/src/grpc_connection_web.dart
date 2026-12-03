import 'package:grpc/grpc_web.dart';

import 'grpc_connection_types.dart';

export 'grpc_connection_types.dart' show GrpcProviderConnection;

GrpcProviderConnection createNativeGrpcConnection({
  required String host,
  required int port,
  required bool secure,
}) => throw UnsupportedError('native gRPC is unavailable in a browser');

GrpcProviderConnection createWebGrpcConnection({required Uri endpoint}) {
  if (!endpoint.isAbsolute || endpoint.hasFragment) {
    throw ArgumentError.value(endpoint, 'endpoint', 'must be absolute');
  }
  return _WebGrpcProviderConnection(GrpcWebClientChannel.xhr(endpoint));
}

String? grpcErrorCode(Object error) {
  return error is GrpcError ? error.codeName : null;
}

final class _WebGrpcProviderConnection implements GrpcProviderConnection {
  const _WebGrpcProviderConnection(this.channel);

  @override
  final GrpcWebClientChannel channel;

  @override
  Future<void> close() => channel.shutdown();
}
