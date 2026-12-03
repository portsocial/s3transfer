import 'package:grpc/service_api.dart';

abstract interface class GrpcProviderConnection {
  ClientChannel get channel;

  Future<void> close();
}
