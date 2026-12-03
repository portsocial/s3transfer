import 'grpc_connection_types.dart';

export 'grpc_connection_types.dart' show GrpcProviderConnection;

GrpcProviderConnection createNativeGrpcConnection({
  required String host,
  required int port,
  required bool secure,
}) => throw UnsupportedError('native gRPC is unavailable on this platform');

GrpcProviderConnection createWebGrpcConnection({required Uri endpoint}) =>
    throw UnsupportedError('gRPC-Web is unavailable on this platform');

String? grpcErrorCode(Object error) => null;
