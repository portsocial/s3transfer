// This is a generated file - do not edit.
//
// Generated from s3transfer/v1/transfer.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $1;

import 'transfer.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'transfer.pbenum.dart';

/// HttpHeader is an exact header required by the presigned request signature.
class HttpHeader extends $pb.GeneratedMessage {
  factory HttpHeader({
    $core.String? name,
    $core.String? value,
  }) {
    final result = HttpHeader._();
    if (name != null) result.name = name;
    if (value != null) result.value = value;
    return result;
  }

  HttpHeader._();

  factory HttpHeader.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      HttpHeader()..mergeFromBuffer(data, registry);
  factory HttpHeader.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      HttpHeader()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'HttpHeader',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: HttpHeader.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aOS(2, _omitFieldNames ? '' : 'value')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  HttpHeader clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  HttpHeader copyWith(void Function(HttpHeader) updates) =>
      super.copyWith((message) => updates(message as HttpHeader)) as HttpHeader;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use HttpHeader() / HttpHeader.new instead')
  static HttpHeader create() => HttpHeader._();
  static $pb.GeneratedMessage $_createMessage() => HttpHeader._();
  @$core.override
  HttpHeader createEmptyInstance() => HttpHeader._();
  @$core.pragma('dart2js:noInline')
  static HttpHeader getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<HttpHeader>(HttpHeader.$_createMessage);
  static HttpHeader? _defaultInstance;

  /// Case-insensitive HTTP field name.
  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  /// Exact signed header value. Values are not logged.
  @$pb.TagNumber(2)
  $core.String get value => $_getSZ(1);
  @$pb.TagNumber(2)
  set value($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => $_clearField(2);
}

/// SignedRequest is opaque object-storage authorization.
class SignedRequest extends $pb.GeneratedMessage {
  factory SignedRequest({
    $core.String? url,
    HttpMethod? method,
    $core.Iterable<HttpHeader>? headers,
    $1.Timestamp? expiresAt,
  }) {
    final result = SignedRequest._();
    if (url != null) result.url = url;
    if (method != null) result.method = method;
    if (headers != null) result.headers.addAll(headers);
    if (expiresAt != null) result.expiresAt = expiresAt;
    return result;
  }

  SignedRequest._();

  factory SignedRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SignedRequest()..mergeFromBuffer(data, registry);
  factory SignedRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SignedRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SignedRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: SignedRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'url')
    ..aE<HttpMethod>(2, _omitFieldNames ? '' : 'method',
        enumValues: HttpMethod.values)
    ..pPM<HttpHeader>(3, _omitFieldNames ? '' : 'headers',
        subBuilder: HttpHeader.$_createMessage)
    ..aOM<$1.Timestamp>(4, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $1.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SignedRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SignedRequest copyWith(void Function(SignedRequest) updates) =>
      super.copyWith((message) => updates(message as SignedRequest))
          as SignedRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SignedRequest() / SignedRequest.new instead')
  static SignedRequest create() => SignedRequest._();
  static $pb.GeneratedMessage $_createMessage() => SignedRequest._();
  @$core.override
  SignedRequest createEmptyInstance() => SignedRequest._();
  @$core.pragma('dart2js:noInline')
  static SignedRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SignedRequest>(
          SignedRequest.$_createMessage);
  static SignedRequest? _defaultInstance;

  /// Presigned URL. Clients must not rewrite it.
  @$pb.TagNumber(1)
  $core.String get url => $_getSZ(0);
  @$pb.TagNumber(1)
  set url($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearUrl() => $_clearField(1);

  /// Required request method.
  @$pb.TagNumber(2)
  HttpMethod get method => $_getN(1);
  @$pb.TagNumber(2)
  set method(HttpMethod value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMethod() => $_has(1);
  @$pb.TagNumber(2)
  void clearMethod() => $_clearField(2);

  /// Exact headers required by the signature.
  @$pb.TagNumber(3)
  $pb.PbList<HttpHeader> get headers => $_getList(2);

  /// Time after which this authorization must not be used.
  @$pb.TagNumber(4)
  $1.Timestamp get expiresAt => $_getN(3);
  @$pb.TagNumber(4)
  set expiresAt($1.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasExpiresAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearExpiresAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $1.Timestamp ensureExpiresAt() => $_ensure(3);
}

/// EncryptionAuthorization binds a transfer to the encrypted-container
/// parameters. The key is sensitive and must not be logged or persisted.
class EncryptionAuthorization extends $pb.GeneratedMessage {
  factory EncryptionAuthorization({
    EncryptionAlgorithm? algorithm,
    $core.List<$core.int>? key,
    $core.List<$core.int>? contextId,
    $core.int? chunkSize,
  }) {
    final result = EncryptionAuthorization._();
    if (algorithm != null) result.algorithm = algorithm;
    if (key != null) result.key = key;
    if (contextId != null) result.contextId = contextId;
    if (chunkSize != null) result.chunkSize = chunkSize;
    return result;
  }

  EncryptionAuthorization._();

  factory EncryptionAuthorization.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EncryptionAuthorization()..mergeFromBuffer(data, registry);
  factory EncryptionAuthorization.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EncryptionAuthorization()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EncryptionAuthorization',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: EncryptionAuthorization.$_createMessage)
    ..aE<EncryptionAlgorithm>(1, _omitFieldNames ? '' : 'algorithm',
        enumValues: EncryptionAlgorithm.values)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'key', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'contextId', $pb.PbFieldType.OY)
    ..aI(4, _omitFieldNames ? '' : 'chunkSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EncryptionAuthorization clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EncryptionAuthorization copyWith(
          void Function(EncryptionAuthorization) updates) =>
      super.copyWith((message) => updates(message as EncryptionAuthorization))
          as EncryptionAuthorization;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use EncryptionAuthorization() / EncryptionAuthorization.new instead')
  static EncryptionAuthorization create() => EncryptionAuthorization._();
  static $pb.GeneratedMessage $_createMessage() => EncryptionAuthorization._();
  @$core.override
  EncryptionAuthorization createEmptyInstance() => EncryptionAuthorization._();
  @$core.pragma('dart2js:noInline')
  static EncryptionAuthorization getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EncryptionAuthorization>(
          EncryptionAuthorization.$_createMessage);
  static EncryptionAuthorization? _defaultInstance;

  /// Envelope algorithm.
  @$pb.TagNumber(1)
  EncryptionAlgorithm get algorithm => $_getN(0);
  @$pb.TagNumber(1)
  set algorithm(EncryptionAlgorithm value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasAlgorithm() => $_has(0);
  @$pb.TagNumber(1)
  void clearAlgorithm() => $_clearField(1);

  /// Object data key. Exactly 32 bytes for AES-256-GCM.
  @$pb.TagNumber(2)
  $core.List<$core.int> get key => $_getN(1);
  @$pb.TagNumber(2)
  set key($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasKey() => $_has(1);
  @$pb.TagNumber(2)
  void clearKey() => $_clearField(2);

  /// Immutable 16-byte encryption context ID.
  @$pb.TagNumber(3)
  $core.List<$core.int> get contextId => $_getN(2);
  @$pb.TagNumber(3)
  set contextId($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasContextId() => $_has(2);
  @$pb.TagNumber(3)
  void clearContextId() => $_clearField(3);

  /// Plaintext bytes per encryption frame.
  @$pb.TagNumber(4)
  $core.int get chunkSize => $_getIZ(3);
  @$pb.TagNumber(4)
  set chunkSize($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasChunkSize() => $_has(3);
  @$pb.TagNumber(4)
  void clearChunkSize() => $_clearField(4);
}

/// InitializeTransferRequest describes one upload intent.
class InitializeTransferRequest extends $pb.GeneratedMessage {
  factory InitializeTransferRequest({
    $core.String? clientTransferId,
    $core.String? objectId,
    $fixnum.Int64? plaintextSize,
    $core.String? contentType,
    EncryptionAlgorithm? encryptionAlgorithm,
    $fixnum.Int64? preferredPartSize,
    $core.int? maximumPartCount,
  }) {
    final result = InitializeTransferRequest._();
    if (clientTransferId != null) result.clientTransferId = clientTransferId;
    if (objectId != null) result.objectId = objectId;
    if (plaintextSize != null) result.plaintextSize = plaintextSize;
    if (contentType != null) result.contentType = contentType;
    if (encryptionAlgorithm != null)
      result.encryptionAlgorithm = encryptionAlgorithm;
    if (preferredPartSize != null) result.preferredPartSize = preferredPartSize;
    if (maximumPartCount != null) result.maximumPartCount = maximumPartCount;
    return result;
  }

  InitializeTransferRequest._();

  factory InitializeTransferRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      InitializeTransferRequest()..mergeFromBuffer(data, registry);
  factory InitializeTransferRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      InitializeTransferRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'InitializeTransferRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: InitializeTransferRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'clientTransferId')
    ..aOS(2, _omitFieldNames ? '' : 'objectId')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'plaintextSize', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(4, _omitFieldNames ? '' : 'contentType')
    ..aE<EncryptionAlgorithm>(5, _omitFieldNames ? '' : 'encryptionAlgorithm',
        enumValues: EncryptionAlgorithm.values)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'preferredPartSize', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(7, _omitFieldNames ? '' : 'maximumPartCount',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InitializeTransferRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InitializeTransferRequest copyWith(
          void Function(InitializeTransferRequest) updates) =>
      super.copyWith((message) => updates(message as InitializeTransferRequest))
          as InitializeTransferRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use InitializeTransferRequest() / InitializeTransferRequest.new instead')
  static InitializeTransferRequest create() => InitializeTransferRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      InitializeTransferRequest._();
  @$core.override
  InitializeTransferRequest createEmptyInstance() =>
      InitializeTransferRequest._();
  @$core.pragma('dart2js:noInline')
  static InitializeTransferRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<InitializeTransferRequest>(
          InitializeTransferRequest.$_createMessage);
  static InitializeTransferRequest? _defaultInstance;

  /// Stable caller intent identifier used for deduplication.
  @$pb.TagNumber(1)
  $core.String get clientTransferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set clientTransferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasClientTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearClientTransferId() => $_clearField(1);

  /// Opaque application object identifier.
  @$pb.TagNumber(2)
  $core.String get objectId => $_getSZ(1);
  @$pb.TagNumber(2)
  set objectId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasObjectId() => $_has(1);
  @$pb.TagNumber(2)
  void clearObjectId() => $_clearField(2);

  /// Exact plaintext length when known. Absence means unknown length.
  @$pb.TagNumber(3)
  $fixnum.Int64 get plaintextSize => $_getI64(2);
  @$pb.TagNumber(3)
  set plaintextSize($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPlaintextSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearPlaintextSize() => $_clearField(3);

  /// Preferred MIME type if it participates in authorization.
  @$pb.TagNumber(4)
  $core.String get contentType => $_getSZ(3);
  @$pb.TagNumber(4)
  set contentType($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasContentType() => $_has(3);
  @$pb.TagNumber(4)
  void clearContentType() => $_clearField(4);

  /// Requested encryption mode.
  @$pb.TagNumber(5)
  EncryptionAlgorithm get encryptionAlgorithm => $_getN(4);
  @$pb.TagNumber(5)
  set encryptionAlgorithm(EncryptionAlgorithm value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasEncryptionAlgorithm() => $_has(4);
  @$pb.TagNumber(5)
  void clearEncryptionAlgorithm() => $_clearField(5);

  /// Preferred logical multipart part size. Zero permits backend defaults.
  @$pb.TagNumber(6)
  $fixnum.Int64 get preferredPartSize => $_getI64(5);
  @$pb.TagNumber(6)
  set preferredPartSize($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPreferredPartSize() => $_has(5);
  @$pb.TagNumber(6)
  void clearPreferredPartSize() => $_clearField(6);

  /// Maximum multipart part count. Zero permits backend defaults.
  @$pb.TagNumber(7)
  $core.int get maximumPartCount => $_getIZ(6);
  @$pb.TagNumber(7)
  set maximumPartCount($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMaximumPartCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearMaximumPartCount() => $_clearField(7);
}

/// UploadPartAuthorization signs exactly one multipart part number.
class UploadPartAuthorization extends $pb.GeneratedMessage {
  factory UploadPartAuthorization({
    $core.int? partNumber,
    SignedRequest? request,
  }) {
    final result = UploadPartAuthorization._();
    if (partNumber != null) result.partNumber = partNumber;
    if (request != null) result.request = request;
    return result;
  }

  UploadPartAuthorization._();

  factory UploadPartAuthorization.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UploadPartAuthorization()..mergeFromBuffer(data, registry);
  factory UploadPartAuthorization.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UploadPartAuthorization()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UploadPartAuthorization',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: UploadPartAuthorization.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'partNumber', fieldType: $pb.PbFieldType.OU3)
    ..aOM<SignedRequest>(2, _omitFieldNames ? '' : 'request',
        subBuilder: SignedRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadPartAuthorization clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadPartAuthorization copyWith(
          void Function(UploadPartAuthorization) updates) =>
      super.copyWith((message) => updates(message as UploadPartAuthorization))
          as UploadPartAuthorization;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UploadPartAuthorization() / UploadPartAuthorization.new instead')
  static UploadPartAuthorization create() => UploadPartAuthorization._();
  static $pb.GeneratedMessage $_createMessage() => UploadPartAuthorization._();
  @$core.override
  UploadPartAuthorization createEmptyInstance() => UploadPartAuthorization._();
  @$core.pragma('dart2js:noInline')
  static UploadPartAuthorization getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UploadPartAuthorization>(
          UploadPartAuthorization.$_createMessage);
  static UploadPartAuthorization? _defaultInstance;

  /// S3 one-based part number.
  @$pb.TagNumber(1)
  $core.int get partNumber => $_getIZ(0);
  @$pb.TagNumber(1)
  set partNumber($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPartNumber() => $_has(0);
  @$pb.TagNumber(1)
  void clearPartNumber() => $_clearField(1);

  /// Opaque presigned part PUT.
  @$pb.TagNumber(2)
  SignedRequest get request => $_getN(1);
  @$pb.TagNumber(2)
  set request(SignedRequest value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRequest() => $_has(1);
  @$pb.TagNumber(2)
  void clearRequest() => $_clearField(2);
  @$pb.TagNumber(2)
  SignedRequest ensureRequest() => $_ensure(1);
}

/// SinglePutAuthorization authorizes one complete object PUT.
class SinglePutAuthorization extends $pb.GeneratedMessage {
  factory SinglePutAuthorization({
    SignedRequest? request,
  }) {
    final result = SinglePutAuthorization._();
    if (request != null) result.request = request;
    return result;
  }

  SinglePutAuthorization._();

  factory SinglePutAuthorization.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SinglePutAuthorization()..mergeFromBuffer(data, registry);
  factory SinglePutAuthorization.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SinglePutAuthorization()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SinglePutAuthorization',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: SinglePutAuthorization.$_createMessage)
    ..aOM<SignedRequest>(1, _omitFieldNames ? '' : 'request',
        subBuilder: SignedRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SinglePutAuthorization clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SinglePutAuthorization copyWith(
          void Function(SinglePutAuthorization) updates) =>
      super.copyWith((message) => updates(message as SinglePutAuthorization))
          as SinglePutAuthorization;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SinglePutAuthorization() / SinglePutAuthorization.new instead')
  static SinglePutAuthorization create() => SinglePutAuthorization._();
  static $pb.GeneratedMessage $_createMessage() => SinglePutAuthorization._();
  @$core.override
  SinglePutAuthorization createEmptyInstance() => SinglePutAuthorization._();
  @$core.pragma('dart2js:noInline')
  static SinglePutAuthorization getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SinglePutAuthorization>(
          SinglePutAuthorization.$_createMessage);
  static SinglePutAuthorization? _defaultInstance;

  /// Opaque presigned PUT.
  @$pb.TagNumber(1)
  SignedRequest get request => $_getN(0);
  @$pb.TagNumber(1)
  set request(SignedRequest value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRequest() => $_has(0);
  @$pb.TagNumber(1)
  void clearRequest() => $_clearField(1);
  @$pb.TagNumber(1)
  SignedRequest ensureRequest() => $_ensure(0);
}

/// MultipartAuthorization describes backend-created multipart state.
class MultipartAuthorization extends $pb.GeneratedMessage {
  factory MultipartAuthorization({
    $core.String? uploadId,
    $fixnum.Int64? partSize,
    $core.int? maximumPartCount,
    $core.Iterable<UploadPartAuthorization>? initialParts,
  }) {
    final result = MultipartAuthorization._();
    if (uploadId != null) result.uploadId = uploadId;
    if (partSize != null) result.partSize = partSize;
    if (maximumPartCount != null) result.maximumPartCount = maximumPartCount;
    if (initialParts != null) result.initialParts.addAll(initialParts);
    return result;
  }

  MultipartAuthorization._();

  factory MultipartAuthorization.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MultipartAuthorization()..mergeFromBuffer(data, registry);
  factory MultipartAuthorization.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MultipartAuthorization()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MultipartAuthorization',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: MultipartAuthorization.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'uploadId')
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'partSize', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'maximumPartCount',
        fieldType: $pb.PbFieldType.OU3)
    ..pPM<UploadPartAuthorization>(4, _omitFieldNames ? '' : 'initialParts',
        subBuilder: UploadPartAuthorization.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultipartAuthorization clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MultipartAuthorization copyWith(
          void Function(MultipartAuthorization) updates) =>
      super.copyWith((message) => updates(message as MultipartAuthorization))
          as MultipartAuthorization;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MultipartAuthorization() / MultipartAuthorization.new instead')
  static MultipartAuthorization create() => MultipartAuthorization._();
  static $pb.GeneratedMessage $_createMessage() => MultipartAuthorization._();
  @$core.override
  MultipartAuthorization createEmptyInstance() => MultipartAuthorization._();
  @$core.pragma('dart2js:noInline')
  static MultipartAuthorization getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MultipartAuthorization>(
          MultipartAuthorization.$_createMessage);
  static MultipartAuthorization? _defaultInstance;

  /// Opaque provider multipart upload identifier.
  @$pb.TagNumber(1)
  $core.String get uploadId => $_getSZ(0);
  @$pb.TagNumber(1)
  set uploadId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUploadId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUploadId() => $_clearField(1);

  /// Exact required plaintext/ciphertext part size chosen by the backend.
  @$pb.TagNumber(2)
  $fixnum.Int64 get partSize => $_getI64(1);
  @$pb.TagNumber(2)
  set partSize($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPartSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPartSize() => $_clearField(2);

  /// Maximum S3 part count permitted for this upload.
  @$pb.TagNumber(3)
  $core.int get maximumPartCount => $_getIZ(2);
  @$pb.TagNumber(3)
  set maximumPartCount($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMaximumPartCount() => $_has(2);
  @$pb.TagNumber(3)
  void clearMaximumPartCount() => $_clearField(3);

  /// Initial bounded set of signed part capabilities.
  @$pb.TagNumber(4)
  $pb.PbList<UploadPartAuthorization> get initialParts => $_getList(3);
}

enum InitializeTransferResponse_Authorization { singlePut, multipart, notSet }

/// InitializeTransferResponse contains the selected upload strategy.
class InitializeTransferResponse extends $pb.GeneratedMessage {
  factory InitializeTransferResponse({
    $core.String? transferId,
    $core.String? objectId,
    TransferStrategy? strategy,
    SinglePutAuthorization? singlePut,
    MultipartAuthorization? multipart,
    EncryptionAuthorization? encryption,
  }) {
    final result = InitializeTransferResponse._();
    if (transferId != null) result.transferId = transferId;
    if (objectId != null) result.objectId = objectId;
    if (strategy != null) result.strategy = strategy;
    if (singlePut != null) result.singlePut = singlePut;
    if (multipart != null) result.multipart = multipart;
    if (encryption != null) result.encryption = encryption;
    return result;
  }

  InitializeTransferResponse._();

  factory InitializeTransferResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      InitializeTransferResponse()..mergeFromBuffer(data, registry);
  factory InitializeTransferResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      InitializeTransferResponse()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, InitializeTransferResponse_Authorization>
      _InitializeTransferResponse_AuthorizationByTag = {
    4: InitializeTransferResponse_Authorization.singlePut,
    5: InitializeTransferResponse_Authorization.multipart,
    0: InitializeTransferResponse_Authorization.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'InitializeTransferResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: InitializeTransferResponse.$_createMessage)
    ..oo(0, [4, 5])
    ..aOS(1, _omitFieldNames ? '' : 'transferId')
    ..aOS(2, _omitFieldNames ? '' : 'objectId')
    ..aE<TransferStrategy>(3, _omitFieldNames ? '' : 'strategy',
        enumValues: TransferStrategy.values)
    ..aOM<SinglePutAuthorization>(4, _omitFieldNames ? '' : 'singlePut',
        subBuilder: SinglePutAuthorization.$_createMessage)
    ..aOM<MultipartAuthorization>(5, _omitFieldNames ? '' : 'multipart',
        subBuilder: MultipartAuthorization.$_createMessage)
    ..aOM<EncryptionAuthorization>(6, _omitFieldNames ? '' : 'encryption',
        subBuilder: EncryptionAuthorization.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InitializeTransferResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  InitializeTransferResponse copyWith(
          void Function(InitializeTransferResponse) updates) =>
      super.copyWith(
              (message) => updates(message as InitializeTransferResponse))
          as InitializeTransferResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use InitializeTransferResponse() / InitializeTransferResponse.new instead')
  static InitializeTransferResponse create() => InitializeTransferResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      InitializeTransferResponse._();
  @$core.override
  InitializeTransferResponse createEmptyInstance() =>
      InitializeTransferResponse._();
  @$core.pragma('dart2js:noInline')
  static InitializeTransferResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<InitializeTransferResponse>(
          InitializeTransferResponse.$_createMessage);
  static InitializeTransferResponse? _defaultInstance;

  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  InitializeTransferResponse_Authorization whichAuthorization() =>
      _InitializeTransferResponse_AuthorizationByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  void clearAuthorization() => $_clearField($_whichOneof(0));

  /// Server-owned transfer identifier.
  @$pb.TagNumber(1)
  $core.String get transferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set transferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTransferId() => $_clearField(1);

  /// Authorized opaque object identifier.
  @$pb.TagNumber(2)
  $core.String get objectId => $_getSZ(1);
  @$pb.TagNumber(2)
  set objectId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasObjectId() => $_has(1);
  @$pb.TagNumber(2)
  void clearObjectId() => $_clearField(2);

  /// Selected upload strategy.
  @$pb.TagNumber(3)
  TransferStrategy get strategy => $_getN(2);
  @$pb.TagNumber(3)
  set strategy(TransferStrategy value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStrategy() => $_has(2);
  @$pb.TagNumber(3)
  void clearStrategy() => $_clearField(3);

  /// Single PUT authorization.
  @$pb.TagNumber(4)
  SinglePutAuthorization get singlePut => $_getN(3);
  @$pb.TagNumber(4)
  set singlePut(SinglePutAuthorization value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasSinglePut() => $_has(3);
  @$pb.TagNumber(4)
  void clearSinglePut() => $_clearField(4);
  @$pb.TagNumber(4)
  SinglePutAuthorization ensureSinglePut() => $_ensure(3);

  /// Multipart upload authorization.
  @$pb.TagNumber(5)
  MultipartAuthorization get multipart => $_getN(4);
  @$pb.TagNumber(5)
  set multipart(MultipartAuthorization value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasMultipart() => $_has(4);
  @$pb.TagNumber(5)
  void clearMultipart() => $_clearField(5);
  @$pb.TagNumber(5)
  MultipartAuthorization ensureMultipart() => $_ensure(4);

  /// Encryption parameters for an encrypted transfer.
  @$pb.TagNumber(6)
  EncryptionAuthorization get encryption => $_getN(5);
  @$pb.TagNumber(6)
  set encryption(EncryptionAuthorization value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasEncryption() => $_has(5);
  @$pb.TagNumber(6)
  void clearEncryption() => $_clearField(6);
  @$pb.TagNumber(6)
  EncryptionAuthorization ensureEncryption() => $_ensure(5);
}

/// PresignPartsRequest asks for a bounded batch of explicit part numbers.
class PresignPartsRequest extends $pb.GeneratedMessage {
  factory PresignPartsRequest({
    $core.String? transferId,
    $core.Iterable<$core.int>? partNumbers,
  }) {
    final result = PresignPartsRequest._();
    if (transferId != null) result.transferId = transferId;
    if (partNumbers != null) result.partNumbers.addAll(partNumbers);
    return result;
  }

  PresignPartsRequest._();

  factory PresignPartsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresignPartsRequest()..mergeFromBuffer(data, registry);
  factory PresignPartsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresignPartsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresignPartsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: PresignPartsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'transferId')
    ..p<$core.int>(2, _omitFieldNames ? '' : 'partNumbers', $pb.PbFieldType.KU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresignPartsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresignPartsRequest copyWith(void Function(PresignPartsRequest) updates) =>
      super.copyWith((message) => updates(message as PresignPartsRequest))
          as PresignPartsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use PresignPartsRequest() / PresignPartsRequest.new instead')
  static PresignPartsRequest create() => PresignPartsRequest._();
  static $pb.GeneratedMessage $_createMessage() => PresignPartsRequest._();
  @$core.override
  PresignPartsRequest createEmptyInstance() => PresignPartsRequest._();
  @$core.pragma('dart2js:noInline')
  static PresignPartsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PresignPartsRequest>(
          PresignPartsRequest.$_createMessage);
  static PresignPartsRequest? _defaultInstance;

  /// Server transfer identifier.
  @$pb.TagNumber(1)
  $core.String get transferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set transferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTransferId() => $_clearField(1);

  /// One-based part numbers to authorize.
  @$pb.TagNumber(2)
  $pb.PbList<$core.int> get partNumbers => $_getList(1);
}

/// PresignPartsResponse contains exactly the requested usable part
/// authorizations in request order.
class PresignPartsResponse extends $pb.GeneratedMessage {
  factory PresignPartsResponse({
    $core.Iterable<UploadPartAuthorization>? parts,
  }) {
    final result = PresignPartsResponse._();
    if (parts != null) result.parts.addAll(parts);
    return result;
  }

  PresignPartsResponse._();

  factory PresignPartsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresignPartsResponse()..mergeFromBuffer(data, registry);
  factory PresignPartsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresignPartsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresignPartsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: PresignPartsResponse.$_createMessage)
    ..pPM<UploadPartAuthorization>(1, _omitFieldNames ? '' : 'parts',
        subBuilder: UploadPartAuthorization.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresignPartsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresignPartsResponse copyWith(void Function(PresignPartsResponse) updates) =>
      super.copyWith((message) => updates(message as PresignPartsResponse))
          as PresignPartsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use PresignPartsResponse() / PresignPartsResponse.new instead')
  static PresignPartsResponse create() => PresignPartsResponse._();
  static $pb.GeneratedMessage $_createMessage() => PresignPartsResponse._();
  @$core.override
  PresignPartsResponse createEmptyInstance() => PresignPartsResponse._();
  @$core.pragma('dart2js:noInline')
  static PresignPartsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PresignPartsResponse>(
          PresignPartsResponse.$_createMessage);
  static PresignPartsResponse? _defaultInstance;

  /// Signed part capabilities.
  @$pb.TagNumber(1)
  $pb.PbList<UploadPartAuthorization> get parts => $_getList(0);
}

/// ListPartsRequest asks the backend to resolve committed multipart state.
class ListPartsRequest extends $pb.GeneratedMessage {
  factory ListPartsRequest({
    $core.String? transferId,
  }) {
    final result = ListPartsRequest._();
    if (transferId != null) result.transferId = transferId;
    return result;
  }

  ListPartsRequest._();

  factory ListPartsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListPartsRequest()..mergeFromBuffer(data, registry);
  factory ListPartsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListPartsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListPartsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: ListPartsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'transferId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPartsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPartsRequest copyWith(void Function(ListPartsRequest) updates) =>
      super.copyWith((message) => updates(message as ListPartsRequest))
          as ListPartsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListPartsRequest() / ListPartsRequest.new instead')
  static ListPartsRequest create() => ListPartsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListPartsRequest._();
  @$core.override
  ListPartsRequest createEmptyInstance() => ListPartsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListPartsRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListPartsRequest>(
          ListPartsRequest.$_createMessage);
  static ListPartsRequest? _defaultInstance;

  /// Server transfer identifier.
  @$pb.TagNumber(1)
  $core.String get transferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set transferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTransferId() => $_clearField(1);
}

/// UploadedPart identifies a committed part and its provider ETag.
class UploadedPart extends $pb.GeneratedMessage {
  factory UploadedPart({
    $core.int? partNumber,
    $core.String? etag,
    $fixnum.Int64? size,
  }) {
    final result = UploadedPart._();
    if (partNumber != null) result.partNumber = partNumber;
    if (etag != null) result.etag = etag;
    if (size != null) result.size = size;
    return result;
  }

  UploadedPart._();

  factory UploadedPart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UploadedPart()..mergeFromBuffer(data, registry);
  factory UploadedPart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UploadedPart()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UploadedPart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: UploadedPart.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'partNumber', fieldType: $pb.PbFieldType.OU3)
    ..aOS(2, _omitFieldNames ? '' : 'etag')
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'size', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadedPart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UploadedPart copyWith(void Function(UploadedPart) updates) =>
      super.copyWith((message) => updates(message as UploadedPart))
          as UploadedPart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UploadedPart() / UploadedPart.new instead')
  static UploadedPart create() => UploadedPart._();
  static $pb.GeneratedMessage $_createMessage() => UploadedPart._();
  @$core.override
  UploadedPart createEmptyInstance() => UploadedPart._();
  @$core.pragma('dart2js:noInline')
  static UploadedPart getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UploadedPart>(
          UploadedPart.$_createMessage);
  static UploadedPart? _defaultInstance;

  /// S3 one-based part number.
  @$pb.TagNumber(1)
  $core.int get partNumber => $_getIZ(0);
  @$pb.TagNumber(1)
  set partNumber($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPartNumber() => $_has(0);
  @$pb.TagNumber(1)
  void clearPartNumber() => $_clearField(1);

  /// Provider-returned ETag without response headers.
  @$pb.TagNumber(2)
  $core.String get etag => $_getSZ(1);
  @$pb.TagNumber(2)
  set etag($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEtag() => $_has(1);
  @$pb.TagNumber(2)
  void clearEtag() => $_clearField(2);

  /// Provider-reported part size.
  @$pb.TagNumber(3)
  $fixnum.Int64 get size => $_getI64(2);
  @$pb.TagNumber(3)
  set size($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearSize() => $_clearField(3);
}

/// ListPartsResponse contains all currently committed parts.
class ListPartsResponse extends $pb.GeneratedMessage {
  factory ListPartsResponse({
    $core.Iterable<UploadedPart>? parts,
  }) {
    final result = ListPartsResponse._();
    if (parts != null) result.parts.addAll(parts);
    return result;
  }

  ListPartsResponse._();

  factory ListPartsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListPartsResponse()..mergeFromBuffer(data, registry);
  factory ListPartsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListPartsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListPartsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: ListPartsResponse.$_createMessage)
    ..pPM<UploadedPart>(1, _omitFieldNames ? '' : 'parts',
        subBuilder: UploadedPart.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPartsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPartsResponse copyWith(void Function(ListPartsResponse) updates) =>
      super.copyWith((message) => updates(message as ListPartsResponse))
          as ListPartsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListPartsResponse() / ListPartsResponse.new instead')
  static ListPartsResponse create() => ListPartsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListPartsResponse._();
  @$core.override
  ListPartsResponse createEmptyInstance() => ListPartsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListPartsResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListPartsResponse>(
          ListPartsResponse.$_createMessage);
  static ListPartsResponse? _defaultInstance;

  /// Committed parts ordered by part number.
  @$pb.TagNumber(1)
  $pb.PbList<UploadedPart> get parts => $_getList(0);
}

/// CompleteTransferRequest commits an ordered multipart manifest.
class CompleteTransferRequest extends $pb.GeneratedMessage {
  factory CompleteTransferRequest({
    $core.String? transferId,
    $core.Iterable<UploadedPart>? parts,
  }) {
    final result = CompleteTransferRequest._();
    if (transferId != null) result.transferId = transferId;
    if (parts != null) result.parts.addAll(parts);
    return result;
  }

  CompleteTransferRequest._();

  factory CompleteTransferRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CompleteTransferRequest()..mergeFromBuffer(data, registry);
  factory CompleteTransferRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CompleteTransferRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CompleteTransferRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: CompleteTransferRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'transferId')
    ..pPM<UploadedPart>(2, _omitFieldNames ? '' : 'parts',
        subBuilder: UploadedPart.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompleteTransferRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompleteTransferRequest copyWith(
          void Function(CompleteTransferRequest) updates) =>
      super.copyWith((message) => updates(message as CompleteTransferRequest))
          as CompleteTransferRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CompleteTransferRequest() / CompleteTransferRequest.new instead')
  static CompleteTransferRequest create() => CompleteTransferRequest._();
  static $pb.GeneratedMessage $_createMessage() => CompleteTransferRequest._();
  @$core.override
  CompleteTransferRequest createEmptyInstance() => CompleteTransferRequest._();
  @$core.pragma('dart2js:noInline')
  static CompleteTransferRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CompleteTransferRequest>(
          CompleteTransferRequest.$_createMessage);
  static CompleteTransferRequest? _defaultInstance;

  /// Server transfer identifier.
  @$pb.TagNumber(1)
  $core.String get transferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set transferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTransferId() => $_clearField(1);

  /// Ordered committed part manifest.
  @$pb.TagNumber(2)
  $pb.PbList<UploadedPart> get parts => $_getList(1);
}

/// CompleteTransferResponse contains the committed object identity.
class CompleteTransferResponse extends $pb.GeneratedMessage {
  factory CompleteTransferResponse({
    $core.String? objectId,
    $core.String? versionId,
    $core.String? etag,
  }) {
    final result = CompleteTransferResponse._();
    if (objectId != null) result.objectId = objectId;
    if (versionId != null) result.versionId = versionId;
    if (etag != null) result.etag = etag;
    return result;
  }

  CompleteTransferResponse._();

  factory CompleteTransferResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CompleteTransferResponse()..mergeFromBuffer(data, registry);
  factory CompleteTransferResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CompleteTransferResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CompleteTransferResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: CompleteTransferResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'objectId')
    ..aOS(2, _omitFieldNames ? '' : 'versionId')
    ..aOS(3, _omitFieldNames ? '' : 'etag')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompleteTransferResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CompleteTransferResponse copyWith(
          void Function(CompleteTransferResponse) updates) =>
      super.copyWith((message) => updates(message as CompleteTransferResponse))
          as CompleteTransferResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CompleteTransferResponse() / CompleteTransferResponse.new instead')
  static CompleteTransferResponse create() => CompleteTransferResponse._();
  static $pb.GeneratedMessage $_createMessage() => CompleteTransferResponse._();
  @$core.override
  CompleteTransferResponse createEmptyInstance() =>
      CompleteTransferResponse._();
  @$core.pragma('dart2js:noInline')
  static CompleteTransferResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CompleteTransferResponse>(
          CompleteTransferResponse.$_createMessage);
  static CompleteTransferResponse? _defaultInstance;

  /// Authorized opaque object identifier.
  @$pb.TagNumber(1)
  $core.String get objectId => $_getSZ(0);
  @$pb.TagNumber(1)
  set objectId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasObjectId() => $_has(0);
  @$pb.TagNumber(1)
  void clearObjectId() => $_clearField(1);

  /// Provider version identifier when available.
  @$pb.TagNumber(2)
  $core.String get versionId => $_getSZ(1);
  @$pb.TagNumber(2)
  set versionId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasVersionId() => $_has(1);
  @$pb.TagNumber(2)
  void clearVersionId() => $_clearField(2);

  /// Provider-reported final ETag.
  @$pb.TagNumber(3)
  $core.String get etag => $_getSZ(2);
  @$pb.TagNumber(3)
  set etag($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasEtag() => $_has(2);
  @$pb.TagNumber(3)
  void clearEtag() => $_clearField(3);
}

/// AbortTransferRequest idempotently abandons multipart state.
class AbortTransferRequest extends $pb.GeneratedMessage {
  factory AbortTransferRequest({
    $core.String? transferId,
  }) {
    final result = AbortTransferRequest._();
    if (transferId != null) result.transferId = transferId;
    return result;
  }

  AbortTransferRequest._();

  factory AbortTransferRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AbortTransferRequest()..mergeFromBuffer(data, registry);
  factory AbortTransferRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AbortTransferRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AbortTransferRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: AbortTransferRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'transferId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AbortTransferRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AbortTransferRequest copyWith(void Function(AbortTransferRequest) updates) =>
      super.copyWith((message) => updates(message as AbortTransferRequest))
          as AbortTransferRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AbortTransferRequest() / AbortTransferRequest.new instead')
  static AbortTransferRequest create() => AbortTransferRequest._();
  static $pb.GeneratedMessage $_createMessage() => AbortTransferRequest._();
  @$core.override
  AbortTransferRequest createEmptyInstance() => AbortTransferRequest._();
  @$core.pragma('dart2js:noInline')
  static AbortTransferRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AbortTransferRequest>(
          AbortTransferRequest.$_createMessage);
  static AbortTransferRequest? _defaultInstance;

  /// Server transfer identifier.
  @$pb.TagNumber(1)
  $core.String get transferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set transferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTransferId() => $_clearField(1);
}

/// AbortTransferResponse confirms the abort or prior absence.
class AbortTransferResponse extends $pb.GeneratedMessage {
  factory AbortTransferResponse({
    $core.bool? aborted,
  }) {
    final result = AbortTransferResponse._();
    if (aborted != null) result.aborted = aborted;
    return result;
  }

  AbortTransferResponse._();

  factory AbortTransferResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AbortTransferResponse()..mergeFromBuffer(data, registry);
  factory AbortTransferResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AbortTransferResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AbortTransferResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: AbortTransferResponse.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'aborted')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AbortTransferResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AbortTransferResponse copyWith(
          void Function(AbortTransferResponse) updates) =>
      super.copyWith((message) => updates(message as AbortTransferResponse))
          as AbortTransferResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AbortTransferResponse() / AbortTransferResponse.new instead')
  static AbortTransferResponse create() => AbortTransferResponse._();
  static $pb.GeneratedMessage $_createMessage() => AbortTransferResponse._();
  @$core.override
  AbortTransferResponse createEmptyInstance() => AbortTransferResponse._();
  @$core.pragma('dart2js:noInline')
  static AbortTransferResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AbortTransferResponse>(
          AbortTransferResponse.$_createMessage);
  static AbortTransferResponse? _defaultInstance;

  /// True when state existed and was aborted during this operation.
  @$pb.TagNumber(1)
  $core.bool get aborted => $_getBF(0);
  @$pb.TagNumber(1)
  set aborted($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAborted() => $_has(0);
  @$pb.TagNumber(1)
  void clearAborted() => $_clearField(1);
}

/// RenewAuthorizationRequest replaces one category of expired capabilities.
class RenewAuthorizationRequest extends $pb.GeneratedMessage {
  factory RenewAuthorizationRequest({
    $core.String? transferId,
    RenewalTarget? target,
    $core.Iterable<$core.int>? partNumbers,
  }) {
    final result = RenewAuthorizationRequest._();
    if (transferId != null) result.transferId = transferId;
    if (target != null) result.target = target;
    if (partNumbers != null) result.partNumbers.addAll(partNumbers);
    return result;
  }

  RenewAuthorizationRequest._();

  factory RenewAuthorizationRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenewAuthorizationRequest()..mergeFromBuffer(data, registry);
  factory RenewAuthorizationRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenewAuthorizationRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenewAuthorizationRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: RenewAuthorizationRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'transferId')
    ..aE<RenewalTarget>(2, _omitFieldNames ? '' : 'target',
        enumValues: RenewalTarget.values)
    ..p<$core.int>(3, _omitFieldNames ? '' : 'partNumbers', $pb.PbFieldType.KU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenewAuthorizationRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenewAuthorizationRequest copyWith(
          void Function(RenewAuthorizationRequest) updates) =>
      super.copyWith((message) => updates(message as RenewAuthorizationRequest))
          as RenewAuthorizationRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RenewAuthorizationRequest() / RenewAuthorizationRequest.new instead')
  static RenewAuthorizationRequest create() => RenewAuthorizationRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      RenewAuthorizationRequest._();
  @$core.override
  RenewAuthorizationRequest createEmptyInstance() =>
      RenewAuthorizationRequest._();
  @$core.pragma('dart2js:noInline')
  static RenewAuthorizationRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RenewAuthorizationRequest>(
          RenewAuthorizationRequest.$_createMessage);
  static RenewAuthorizationRequest? _defaultInstance;

  /// Server transfer identifier.
  @$pb.TagNumber(1)
  $core.String get transferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set transferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTransferId() => $_clearField(1);

  /// Capability category to renew.
  @$pb.TagNumber(2)
  RenewalTarget get target => $_getN(1);
  @$pb.TagNumber(2)
  set target(RenewalTarget value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTarget() => $_has(1);
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField(2);

  /// Explicit part numbers required for multipart part renewal.
  @$pb.TagNumber(3)
  $pb.PbList<$core.int> get partNumbers => $_getList(2);
}

enum RenewAuthorizationResponse_Authorization { request, parts, notSet }

/// RenewAuthorizationResponse contains replacement capabilities.
class RenewAuthorizationResponse extends $pb.GeneratedMessage {
  factory RenewAuthorizationResponse({
    $core.String? transferId,
    SignedRequest? request,
    PresignPartsResponse? parts,
  }) {
    final result = RenewAuthorizationResponse._();
    if (transferId != null) result.transferId = transferId;
    if (request != null) result.request = request;
    if (parts != null) result.parts = parts;
    return result;
  }

  RenewAuthorizationResponse._();

  factory RenewAuthorizationResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenewAuthorizationResponse()..mergeFromBuffer(data, registry);
  factory RenewAuthorizationResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenewAuthorizationResponse()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, RenewAuthorizationResponse_Authorization>
      _RenewAuthorizationResponse_AuthorizationByTag = {
    2: RenewAuthorizationResponse_Authorization.request,
    3: RenewAuthorizationResponse_Authorization.parts,
    0: RenewAuthorizationResponse_Authorization.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenewAuthorizationResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: RenewAuthorizationResponse.$_createMessage)
    ..oo(0, [2, 3])
    ..aOS(1, _omitFieldNames ? '' : 'transferId')
    ..aOM<SignedRequest>(2, _omitFieldNames ? '' : 'request',
        subBuilder: SignedRequest.$_createMessage)
    ..aOM<PresignPartsResponse>(3, _omitFieldNames ? '' : 'parts',
        subBuilder: PresignPartsResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenewAuthorizationResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenewAuthorizationResponse copyWith(
          void Function(RenewAuthorizationResponse) updates) =>
      super.copyWith(
              (message) => updates(message as RenewAuthorizationResponse))
          as RenewAuthorizationResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RenewAuthorizationResponse() / RenewAuthorizationResponse.new instead')
  static RenewAuthorizationResponse create() => RenewAuthorizationResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      RenewAuthorizationResponse._();
  @$core.override
  RenewAuthorizationResponse createEmptyInstance() =>
      RenewAuthorizationResponse._();
  @$core.pragma('dart2js:noInline')
  static RenewAuthorizationResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RenewAuthorizationResponse>(
          RenewAuthorizationResponse.$_createMessage);
  static RenewAuthorizationResponse? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  RenewAuthorizationResponse_Authorization whichAuthorization() =>
      _RenewAuthorizationResponse_AuthorizationByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearAuthorization() => $_clearField($_whichOneof(0));

  /// Server transfer identifier.
  @$pb.TagNumber(1)
  $core.String get transferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set transferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTransferId() => $_clearField(1);

  /// Renewed single PUT or download request.
  @$pb.TagNumber(2)
  SignedRequest get request => $_getN(1);
  @$pb.TagNumber(2)
  set request(SignedRequest value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRequest() => $_has(1);
  @$pb.TagNumber(2)
  void clearRequest() => $_clearField(2);
  @$pb.TagNumber(2)
  SignedRequest ensureRequest() => $_ensure(1);

  /// Renewed multipart part capabilities.
  @$pb.TagNumber(3)
  PresignPartsResponse get parts => $_getN(2);
  @$pb.TagNumber(3)
  set parts(PresignPartsResponse value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasParts() => $_has(2);
  @$pb.TagNumber(3)
  void clearParts() => $_clearField(3);
  @$pb.TagNumber(3)
  PresignPartsResponse ensureParts() => $_ensure(2);
}

/// AuthorizeDownloadRequest describes a direct GET intent.
class AuthorizeDownloadRequest extends $pb.GeneratedMessage {
  factory AuthorizeDownloadRequest({
    $core.String? objectId,
    $core.String? versionId,
    $fixnum.Int64? rangeStart,
    $fixnum.Int64? rangeEnd,
    $core.String? clientTransferId,
  }) {
    final result = AuthorizeDownloadRequest._();
    if (objectId != null) result.objectId = objectId;
    if (versionId != null) result.versionId = versionId;
    if (rangeStart != null) result.rangeStart = rangeStart;
    if (rangeEnd != null) result.rangeEnd = rangeEnd;
    if (clientTransferId != null) result.clientTransferId = clientTransferId;
    return result;
  }

  AuthorizeDownloadRequest._();

  factory AuthorizeDownloadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorizeDownloadRequest()..mergeFromBuffer(data, registry);
  factory AuthorizeDownloadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorizeDownloadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorizeDownloadRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: AuthorizeDownloadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'objectId')
    ..aOS(2, _omitFieldNames ? '' : 'versionId')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'rangeStart', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'rangeEnd', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(5, _omitFieldNames ? '' : 'clientTransferId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorizeDownloadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorizeDownloadRequest copyWith(
          void Function(AuthorizeDownloadRequest) updates) =>
      super.copyWith((message) => updates(message as AuthorizeDownloadRequest))
          as AuthorizeDownloadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorizeDownloadRequest() / AuthorizeDownloadRequest.new instead')
  static AuthorizeDownloadRequest create() => AuthorizeDownloadRequest._();
  static $pb.GeneratedMessage $_createMessage() => AuthorizeDownloadRequest._();
  @$core.override
  AuthorizeDownloadRequest createEmptyInstance() =>
      AuthorizeDownloadRequest._();
  @$core.pragma('dart2js:noInline')
  static AuthorizeDownloadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AuthorizeDownloadRequest>(
          AuthorizeDownloadRequest.$_createMessage);
  static AuthorizeDownloadRequest? _defaultInstance;

  /// Opaque application object identifier.
  @$pb.TagNumber(1)
  $core.String get objectId => $_getSZ(0);
  @$pb.TagNumber(1)
  set objectId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasObjectId() => $_has(0);
  @$pb.TagNumber(1)
  void clearObjectId() => $_clearField(1);

  /// Optional provider version identifier.
  @$pb.TagNumber(2)
  $core.String get versionId => $_getSZ(1);
  @$pb.TagNumber(2)
  set versionId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasVersionId() => $_has(1);
  @$pb.TagNumber(2)
  void clearVersionId() => $_clearField(2);

  /// Inclusive range start when a ranged GET is requested.
  @$pb.TagNumber(3)
  $fixnum.Int64 get rangeStart => $_getI64(2);
  @$pb.TagNumber(3)
  set rangeStart($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRangeStart() => $_has(2);
  @$pb.TagNumber(3)
  void clearRangeStart() => $_clearField(3);

  /// Inclusive range end. It must be present with range_start.
  @$pb.TagNumber(4)
  $fixnum.Int64 get rangeEnd => $_getI64(3);
  @$pb.TagNumber(4)
  set rangeEnd($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRangeEnd() => $_has(3);
  @$pb.TagNumber(4)
  void clearRangeEnd() => $_clearField(4);

  /// Stable caller intent identifier used by backend audit/idempotency.
  @$pb.TagNumber(5)
  $core.String get clientTransferId => $_getSZ(4);
  @$pb.TagNumber(5)
  set clientTransferId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasClientTransferId() => $_has(4);
  @$pb.TagNumber(5)
  void clearClientTransferId() => $_clearField(5);
}

/// AuthorizeDownloadResponse contains a direct presigned GET.
class AuthorizeDownloadResponse extends $pb.GeneratedMessage {
  factory AuthorizeDownloadResponse({
    $core.String? transferId,
    SignedRequest? request,
    EncryptionAuthorization? encryption,
    $fixnum.Int64? objectSize,
    $core.String? versionId,
  }) {
    final result = AuthorizeDownloadResponse._();
    if (transferId != null) result.transferId = transferId;
    if (request != null) result.request = request;
    if (encryption != null) result.encryption = encryption;
    if (objectSize != null) result.objectSize = objectSize;
    if (versionId != null) result.versionId = versionId;
    return result;
  }

  AuthorizeDownloadResponse._();

  factory AuthorizeDownloadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorizeDownloadResponse()..mergeFromBuffer(data, registry);
  factory AuthorizeDownloadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AuthorizeDownloadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AuthorizeDownloadResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 's3transfer.v1'),
      createEmptyInstance: AuthorizeDownloadResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'transferId')
    ..aOM<SignedRequest>(2, _omitFieldNames ? '' : 'request',
        subBuilder: SignedRequest.$_createMessage)
    ..aOM<EncryptionAuthorization>(3, _omitFieldNames ? '' : 'encryption',
        subBuilder: EncryptionAuthorization.$_createMessage)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'objectSize', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(5, _omitFieldNames ? '' : 'versionId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorizeDownloadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AuthorizeDownloadResponse copyWith(
          void Function(AuthorizeDownloadResponse) updates) =>
      super.copyWith((message) => updates(message as AuthorizeDownloadResponse))
          as AuthorizeDownloadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AuthorizeDownloadResponse() / AuthorizeDownloadResponse.new instead')
  static AuthorizeDownloadResponse create() => AuthorizeDownloadResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      AuthorizeDownloadResponse._();
  @$core.override
  AuthorizeDownloadResponse createEmptyInstance() =>
      AuthorizeDownloadResponse._();
  @$core.pragma('dart2js:noInline')
  static AuthorizeDownloadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AuthorizeDownloadResponse>(
          AuthorizeDownloadResponse.$_createMessage);
  static AuthorizeDownloadResponse? _defaultInstance;

  /// Server-owned transfer identifier.
  @$pb.TagNumber(1)
  $core.String get transferId => $_getSZ(0);
  @$pb.TagNumber(1)
  set transferId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTransferId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTransferId() => $_clearField(1);

  /// Opaque authorized GET.
  @$pb.TagNumber(2)
  SignedRequest get request => $_getN(1);
  @$pb.TagNumber(2)
  set request(SignedRequest value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRequest() => $_has(1);
  @$pb.TagNumber(2)
  void clearRequest() => $_clearField(2);
  @$pb.TagNumber(2)
  SignedRequest ensureRequest() => $_ensure(1);

  /// Object encryption parameters when the object is encrypted.
  @$pb.TagNumber(3)
  EncryptionAuthorization get encryption => $_getN(2);
  @$pb.TagNumber(3)
  set encryption(EncryptionAuthorization value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasEncryption() => $_has(2);
  @$pb.TagNumber(3)
  void clearEncryption() => $_clearField(3);
  @$pb.TagNumber(3)
  EncryptionAuthorization ensureEncryption() => $_ensure(2);

  /// Exact encrypted object size when known.
  @$pb.TagNumber(4)
  $fixnum.Int64 get objectSize => $_getI64(3);
  @$pb.TagNumber(4)
  set objectSize($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasObjectSize() => $_has(3);
  @$pb.TagNumber(4)
  void clearObjectSize() => $_clearField(4);

  /// Provider version identifier when available.
  @$pb.TagNumber(5)
  $core.String get versionId => $_getSZ(4);
  @$pb.TagNumber(5)
  set versionId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasVersionId() => $_has(4);
  @$pb.TagNumber(5)
  void clearVersionId() => $_clearField(5);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
