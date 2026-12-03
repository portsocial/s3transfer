import 'package:grpc/grpc.dart';

import 'grpc_connection_types.dart';

export 'grpc_connection_types.dart' show GrpcProviderConnection;

GrpcProviderConnection createNativeGrpcConnection({
  required String host,
  required int port,
  required bool secure,
}) {
  return _NativeGrpcProviderConnection(
    ClientChannel(
      host,
      port: port,
      options: ChannelOptions(
        credentials: secure
            ? const ChannelCredentials.secure()
            : const ChannelCredentials.insecure(),
      ),
    ),
  );
}

GrpcProviderConnection createWebGrpcConnection({required Uri endpoint}) =>
    throw UnsupportedError('gRPC-Web is unavailable on native Dart');

String? grpcErrorCode(Object error) {
  return error is GrpcError ? error.codeName : null;
}

final class _NativeGrpcProviderConnection implements GrpcProviderConnection {
  const _NativeGrpcProviderConnection(this.channel);

  @override
  final ClientChannel channel;

  @override
  Future<void> close() => channel.shutdown();
}
