import 'package:meta/meta.dart';

import 'authorization.dart';

enum TransferUploadStrategy { singlePut, multipart }

enum TransferEncryptionAlgorithm { none, aes256Gcm }

@immutable
final class UploadAuthorizationRequest {
  const UploadAuthorizationRequest({
    required this.clientTransferId,
    required this.objectId,
    required this.size,
    required this.contentType,
    required this.encryption,
    required this.preferredPartSize,
    required this.maximumPartCount,
  });

  final String clientTransferId;
  final String objectId;
  final int? size;
  final String? contentType;
  final TransferEncryptionAlgorithm encryption;
  final int preferredPartSize;
  final int maximumPartCount;
}

@immutable
final class UploadInitialization {
  const UploadInitialization._({
    required this.strategy,
    required this.transferId,
    required this.objectId,
    this.singleRequest,
    this.uploadId,
    this.partSize,
    this.maximumPartCount,
    this.initialParts = const [],
    this.encryption,
    this.completeSinglePut,
  });

  factory UploadInitialization.single({
    required String transferId,
    required String objectId,
    required PresignedTransferRequest request,
    TransferEncryptionAuthorization? encryption,
    Future<void> Function()? completeSinglePut,
  }) {
    return UploadInitialization._(
      strategy: TransferUploadStrategy.singlePut,
      transferId: transferId,
      objectId: objectId,
      singleRequest: request,
      encryption: encryption,
      completeSinglePut: completeSinglePut,
    );
  }

  factory UploadInitialization.multipart({
    required String transferId,
    required String objectId,
    required String uploadId,
    required int partSize,
    required int maximumPartCount,
    required List<PresignedUploadPart> initialParts,
    TransferEncryptionAuthorization? encryption,
  }) {
    return UploadInitialization._(
      strategy: TransferUploadStrategy.multipart,
      transferId: transferId,
      objectId: objectId,
      uploadId: uploadId,
      partSize: partSize,
      maximumPartCount: maximumPartCount,
      initialParts: List.unmodifiable(initialParts),
      encryption: encryption,
    );
  }

  final TransferUploadStrategy strategy;
  final String transferId;
  final String objectId;
  final PresignedTransferRequest? singleRequest;
  final String? uploadId;
  final int? partSize;
  final int? maximumPartCount;
  final List<PresignedUploadPart> initialParts;
  final TransferEncryptionAuthorization? encryption;

  /// Finalizes a backend-managed single PUT after storage accepts the upload.
  final Future<void> Function()? completeSinglePut;
}

@immutable
final class TransferEncryptionAuthorization {
  const TransferEncryptionAuthorization({
    required this.algorithm,
    required this.key,
    required this.contextId,
    required this.chunkSize,
  });

  final TransferEncryptionAlgorithm algorithm;
  final List<int> key;
  final List<int> contextId;
  final int chunkSize;
}

@immutable
final class PresignedUploadPart {
  const PresignedUploadPart({required this.partNumber, required this.request});

  final int partNumber;
  final PresignedTransferRequest request;
}

@immutable
final class UploadedTransferPart {
  const UploadedTransferPart({
    required this.partNumber,
    required this.etag,
    required this.size,
  });

  final int partNumber;
  final String etag;
  final int size;
}

@immutable
final class PresignPartsRequest {
  const PresignPartsRequest({
    required this.transferId,
    required this.objectId,
    required this.uploadId,
    required this.partNumbers,
  });

  final String transferId;
  final String objectId;
  final String uploadId;
  final List<int> partNumbers;
}

@immutable
final class ListPartsRequest {
  const ListPartsRequest({
    required this.transferId,
    required this.objectId,
    required this.uploadId,
  });

  final String transferId;
  final String objectId;
  final String uploadId;
}

@immutable
final class MultipartCompleteRequest {
  const MultipartCompleteRequest({
    required this.transferId,
    required this.objectId,
    required this.uploadId,
    required this.parts,
  });

  final String transferId;
  final String objectId;
  final String uploadId;
  final List<UploadedTransferPart> parts;
}

@immutable
final class MultipartCompletion {
  const MultipartCompletion({
    required this.objectId,
    this.etag,
    this.versionId,
  });

  final String objectId;
  final String? etag;
  final String? versionId;
}

@immutable
final class AbortMultipartRequest {
  const AbortMultipartRequest({
    required this.transferId,
    required this.objectId,
    required this.uploadId,
  });

  final String transferId;
  final String objectId;
  final String uploadId;
}

/// Communicates with an application backend without exposing gRPC/protobuf
/// types in the core transfer abstraction.
abstract interface class TransferAuthorizationProvider {
  Future<UploadInitialization> initializeUpload(
    UploadAuthorizationRequest request,
  );

  Future<List<PresignedUploadPart>> presignParts(PresignPartsRequest request);

  Future<List<UploadedTransferPart>> listParts(ListPartsRequest request);

  Future<MultipartCompletion> completeMultipart(
    MultipartCompleteRequest request,
  );

  Future<void> abortMultipart(AbortMultipartRequest request);
}

@immutable
final class DownloadAuthorizationRequest {
  const DownloadAuthorizationRequest({
    required this.clientTransferId,
    required this.objectId,
    this.versionId,
    this.rangeStart,
    this.rangeEnd,
  });

  final String clientTransferId;
  final String objectId;
  final String? versionId;
  final BigInt? rangeStart;
  final BigInt? rangeEnd;
}

@immutable
final class DownloadAuthorization {
  const DownloadAuthorization({
    required this.transferId,
    required this.objectId,
    required this.request,
    this.versionId,
    this.encryption,
    this.objectSize,
  });

  final String transferId;
  final String objectId;
  final String? versionId;
  final PresignedTransferRequest request;
  final TransferEncryptionAuthorization? encryption;
  final BigInt? objectSize;
}

abstract interface class TransferDownloadAuthorizationProvider {
  Future<DownloadAuthorization> authorizeDownload(
    DownloadAuthorizationRequest request,
  );
}
