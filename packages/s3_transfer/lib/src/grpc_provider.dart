import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:grpc/service_api.dart';

import 'authorization.dart';
import 'authorization_provider.dart';
import 'errors.dart';
import 'grpc_connection.dart'
    if (dart.library.js_interop) 'grpc_connection_web.dart'
    if (dart.library.io) 'grpc_connection_io.dart';
import 'generated/s3transfer/v1/transfer.pb.dart' as pb;
import 'generated/s3transfer/v1/transfer.pbgrpc.dart'
    show TransferServiceClient;

abstract interface class TransferServiceRpc {
  Future<pb.InitializeTransferResponse> initializeTransfer(
    pb.InitializeTransferRequest request,
  );
  Future<pb.PresignPartsResponse> presignParts(pb.PresignPartsRequest request);
  Future<pb.ListPartsResponse> listParts(pb.ListPartsRequest request);
  Future<pb.CompleteTransferResponse> completeTransfer(
    pb.CompleteTransferRequest request,
  );
  Future<pb.AbortTransferResponse> abortTransfer(
    pb.AbortTransferRequest request,
  );
  Future<pb.AuthorizeDownloadResponse> authorizeDownload(
    pb.AuthorizeDownloadRequest request,
  );
}

final class GrpcTransferServiceRpc implements TransferServiceRpc {
  GrpcTransferServiceRpc(this._client, {this.timeout});

  final TransferServiceClient _client;
  final Duration? timeout;

  CallOptions get _options => CallOptions(timeout: timeout);

  @override
  Future<pb.InitializeTransferResponse> initializeTransfer(
    pb.InitializeTransferRequest request,
  ) {
    return _client.initializeTransfer(request, options: _options);
  }

  @override
  Future<pb.PresignPartsResponse> presignParts(pb.PresignPartsRequest request) {
    return _client.presignParts(request, options: _options);
  }

  @override
  Future<pb.ListPartsResponse> listParts(pb.ListPartsRequest request) {
    return _client.listParts(request, options: _options);
  }

  @override
  Future<pb.CompleteTransferResponse> completeTransfer(
    pb.CompleteTransferRequest request,
  ) {
    return _client.completeTransfer(request, options: _options);
  }

  @override
  Future<pb.AbortTransferResponse> abortTransfer(
    pb.AbortTransferRequest request,
  ) {
    return _client.abortTransfer(request, options: _options);
  }

  @override
  Future<pb.AuthorizeDownloadResponse> authorizeDownload(
    pb.AuthorizeDownloadRequest request,
  ) {
    return _client.authorizeDownload(request, options: _options);
  }
}

final class GrpcTransferAuthorizationProvider
    implements
        TransferAuthorizationProvider,
        TransferDownloadAuthorizationProvider {
  GrpcTransferAuthorizationProvider({
    required TransferServiceRpc rpc,
    GrpcProviderConnection? ownedConnection,
  }) : this._(rpc, ownedConnection);

  GrpcTransferAuthorizationProvider._(this._rpc, this._ownedConnection);

  factory GrpcTransferAuthorizationProvider.native({
    required String host,
    required int port,
    bool secure = true,
    Duration? requestTimeout,
  }) {
    if (!secure && !_isLoopbackHost(host)) {
      throw const S3TransferConfigurationException(
        'insecure native gRPC is limited to loopback hosts',
      );
    }
    final connection = createNativeGrpcConnection(
      host: host,
      port: port,
      secure: secure,
    );
    return GrpcTransferAuthorizationProvider(
      rpc: GrpcTransferServiceRpc(
        TransferServiceClient(connection.channel),
        timeout: requestTimeout,
      ),
      ownedConnection: connection,
    );
  }

  factory GrpcTransferAuthorizationProvider.web({
    required Uri endpoint,
    Duration? requestTimeout,
  }) {
    if (!endpoint.isAbsolute ||
        !endpoint.hasAuthority ||
        endpoint.host.isEmpty ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasFragment) {
      throw const S3TransferConfigurationException(
        'gRPC-Web endpoint must be an absolute hierarchical URL',
      );
    }
    if (endpoint.scheme != 'https' &&
        (endpoint.scheme != 'http' || !_isLoopbackHost(endpoint.host))) {
      throw const S3TransferConfigurationException(
        'gRPC-Web requires HTTPS outside loopback',
      );
    }
    final connection = createWebGrpcConnection(endpoint: endpoint);
    return GrpcTransferAuthorizationProvider(
      rpc: GrpcTransferServiceRpc(
        TransferServiceClient(connection.channel),
        timeout: requestTimeout,
      ),
      ownedConnection: connection,
    );
  }

  static bool _isLoopbackHost(String host) {
    final normalized = host.toLowerCase();
    return normalized == 'localhost' ||
        normalized == '127.0.0.1' ||
        normalized == '::1';
  }

  final TransferServiceRpc _rpc;
  final GrpcProviderConnection? _ownedConnection;

  Future<void> close() async {
    await _ownedConnection?.close();
  }

  @override
  Future<UploadInitialization> initializeUpload(
    UploadAuthorizationRequest request,
  ) {
    return _guard(() async {
      final response = await _rpc.initializeTransfer(
        pb.InitializeTransferRequest(
          clientTransferId: request.clientTransferId,
          objectId: request.objectId,
          plaintextSize: request.size == null ? null : _uint64(request.size!),
          contentType: request.contentType ?? '',
          encryptionAlgorithm: _encryptionAlgorithm(request.encryption),
          preferredPartSize: _uint64(request.preferredPartSize),
          maximumPartCount: request.maximumPartCount,
        ),
      );
      final encryption = response.hasEncryption()
          ? _mapEncryption(response.encryption)
          : null;
      final transferId = response.transferId;
      if (transferId.isEmpty || response.objectId.isEmpty) {
        throw const S3TransferAuthorizationException(
          'authorization service returned an invalid transfer identity',
        );
      }
      return switch (response.strategy) {
        pb.TransferStrategy.TRANSFER_STRATEGY_SINGLE_PUT
            when response.hasSinglePut() =>
          UploadInitialization.single(
            transferId: transferId,
            objectId: response.objectId,
            request: _mapSignedRequest(
              response.singlePut.request,
              expectedMethod: TransferHttpMethod.put,
            ),
            encryption: encryption,
            completeSinglePut: () => _guard(() async {
              await _rpc.completeTransfer(
                pb.CompleteTransferRequest(transferId: transferId),
              );
            }),
          ),
        pb.TransferStrategy.TRANSFER_STRATEGY_MULTIPART
            when response.hasMultipart() &&
                response.multipart.uploadId.isNotEmpty =>
          UploadInitialization.multipart(
            transferId: transferId,
            objectId: response.objectId,
            uploadId: response.multipart.uploadId,
            partSize: _safeInt(response.multipart.partSize, 'part size'),
            maximumPartCount: response.multipart.maximumPartCount,
            initialParts: response.multipart.initialParts
                .map(_mapPart)
                .toList(growable: false),
            encryption: encryption,
          ),
        _ => throw const S3TransferAuthorizationException(
          'authorization service returned an unsupported upload strategy',
        ),
      };
    });
  }

  @override
  Future<List<PresignedUploadPart>> presignParts(PresignPartsRequest request) {
    return _guard(() async {
      final response = await _rpc.presignParts(
        pb.PresignPartsRequest(
          transferId: request.transferId,
          partNumbers: request.partNumbers,
        ),
      );
      return response.parts.map(_mapPart).toList(growable: false);
    });
  }

  @override
  Future<List<UploadedTransferPart>> listParts(ListPartsRequest request) {
    return _guard(() async {
      final response = await _rpc.listParts(
        pb.ListPartsRequest(transferId: request.transferId),
      );
      return response.parts
          .map(
            (part) => UploadedTransferPart(
              partNumber: part.partNumber,
              etag: part.etag,
              size: _safeInt(part.size, 'part size'),
            ),
          )
          .toList(growable: false);
    });
  }

  @override
  Future<MultipartCompletion> completeMultipart(
    MultipartCompleteRequest request,
  ) {
    return _guard(() async {
      final response = await _rpc.completeTransfer(
        pb.CompleteTransferRequest(
          transferId: request.transferId,
          parts: request.parts.map(
            (part) => pb.UploadedPart(
              partNumber: part.partNumber,
              etag: part.etag,
              size: _uint64(part.size),
            ),
          ),
        ),
      );
      return MultipartCompletion(
        objectId: response.objectId,
        etag: response.etag.isEmpty ? null : response.etag,
        versionId: response.versionId.isEmpty ? null : response.versionId,
      );
    });
  }

  @override
  Future<void> abortMultipart(AbortMultipartRequest request) {
    return _guard(() async {
      await _rpc.abortTransfer(
        pb.AbortTransferRequest(transferId: request.transferId),
      );
    });
  }

  @override
  Future<DownloadAuthorization> authorizeDownload(
    DownloadAuthorizationRequest request,
  ) {
    return _guard(() async {
      final response = await _rpc.authorizeDownload(
        pb.AuthorizeDownloadRequest(
          objectId: request.objectId,
          versionId: request.versionId ?? '',
          rangeStart: request.rangeStart == null
              ? null
              : _bigUint64(request.rangeStart!),
          rangeEnd: request.rangeEnd == null
              ? null
              : _bigUint64(request.rangeEnd!),
          clientTransferId: request.clientTransferId,
        ),
      );
      if (response.transferId.isEmpty || !response.hasRequest()) {
        throw const S3TransferAuthorizationException(
          'authorization service returned an invalid download authorization',
        );
      }
      return DownloadAuthorization(
        transferId: response.transferId,
        objectId: request.objectId,
        request: _mapSignedRequest(
          response.request,
          expectedMethod: TransferHttpMethod.get,
        ),
        versionId: response.versionId.isEmpty ? null : response.versionId,
        encryption: response.hasEncryption()
            ? _mapEncryption(response.encryption)
            : null,
        objectSize: response.hasObjectSize()
            ? BigInt.parse(response.objectSize.toString())
            : null,
      );
    });
  }
}

Future<T> _guard<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } on S3TransferException {
    rethrow;
  } on FormatException catch (error, stackTrace) {
    throw S3TransferAuthorizationException(
      'authorization service returned invalid protocol data',
      cause: error,
      stackTrace: stackTrace,
    );
  } catch (error, stackTrace) {
    final code = grpcErrorCode(error);
    if (code == null) {
      Error.throwWithStackTrace(error, stackTrace);
    }
    throw S3TransferAuthorizationException(
      'authorization service rejected the transfer (gRPC $code)',
      cause: error,
      stackTrace: stackTrace,
    );
  }
}

pb.EncryptionAlgorithm _encryptionAlgorithm(
  TransferEncryptionAlgorithm algorithm,
) {
  return switch (algorithm) {
    TransferEncryptionAlgorithm.none =>
      pb.EncryptionAlgorithm.ENCRYPTION_ALGORITHM_NONE,
    TransferEncryptionAlgorithm.aes256Gcm =>
      pb.EncryptionAlgorithm.ENCRYPTION_ALGORITHM_AES_256_GCM,
  };
}

TransferEncryptionAuthorization _mapEncryption(
  pb.EncryptionAuthorization authorization,
) {
  final algorithm = switch (authorization.algorithm) {
    pb.EncryptionAlgorithm.ENCRYPTION_ALGORITHM_AES_256_GCM =>
      TransferEncryptionAlgorithm.aes256Gcm,
    _ => throw const S3TransferAuthorizationException(
      'authorization service returned an unsupported encryption algorithm',
    ),
  };
  if (authorization.key.length != 32 ||
      authorization.contextId.length != 16 ||
      authorization.chunkSize < 1 ||
      authorization.chunkSize > 1024 * 1024) {
    throw const S3TransferAuthorizationException(
      'authorization service returned invalid encryption parameters',
    );
  }
  return TransferEncryptionAuthorization(
    algorithm: algorithm,
    key: List<int>.unmodifiable(authorization.key),
    contextId: List<int>.unmodifiable(authorization.contextId),
    chunkSize: authorization.chunkSize,
  );
}

PresignedUploadPart _mapPart(pb.UploadPartAuthorization authorization) {
  return PresignedUploadPart(
    partNumber: authorization.partNumber,
    request: _mapSignedRequest(
      authorization.request,
      expectedMethod: TransferHttpMethod.put,
    ),
  );
}

PresignedTransferRequest _mapSignedRequest(
  pb.SignedRequest request, {
  required TransferHttpMethod expectedMethod,
}) {
  final method = switch (request.method) {
    pb.HttpMethod.HTTP_METHOD_GET => TransferHttpMethod.get,
    pb.HttpMethod.HTTP_METHOD_PUT => TransferHttpMethod.put,
    _ => throw const S3TransferAuthorizationException(
      'authorization service returned an unsupported HTTP method',
    ),
  };
  if (method != expectedMethod ||
      request.url.isEmpty ||
      !request.hasExpiresAt()) {
    throw const S3TransferAuthorizationException(
      'authorization service returned an invalid signed request',
    );
  }
  final headers = <String, String>{};
  for (final header in request.headers) {
    final normalizedName = header.name.toLowerCase();
    if (normalizedName.isEmpty || headers.containsKey(normalizedName)) {
      throw const S3TransferAuthorizationException(
        'authorization service returned invalid signed headers',
      );
    }
    headers[normalizedName] = header.value;
  }
  return PresignedTransferRequest(
    url: request.url,
    method: method,
    expiresAt: request.expiresAt.toDateTime(),
    headers: Map<String, String>.unmodifiable(headers),
  );
}

Int64 _uint64(int value) {
  if (value < 0) {
    throw const S3TransferConfigurationException(
      'uint64 protocol values cannot be negative',
    );
  }
  return Int64.parseInt(value.toString());
}

Int64 _bigUint64(BigInt value) {
  if (value.isNegative || value > BigInt.parse('18446744073709551615')) {
    throw const S3TransferConfigurationException(
      'protocol value is outside the unsigned 64-bit range',
    );
  }
  return Int64.parseInt(value.toString());
}

int _safeInt(Int64 value, String label) {
  final parsed = BigInt.parse(value.toString());
  if (parsed.isNegative || parsed > BigInt.from(0x1fffffffffffff)) {
    throw S3TransferAuthorizationException(
      'authorization service returned an invalid $label',
    );
  }
  return parsed.toInt();
}
