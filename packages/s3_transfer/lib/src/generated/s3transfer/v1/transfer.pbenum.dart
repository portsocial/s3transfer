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

import 'package:protobuf/protobuf.dart' as $pb;

/// TransferStrategy is the backend-selected object upload mechanism.
class TransferStrategy extends $pb.ProtobufEnum {
  /// No transfer strategy was selected.
  static const TransferStrategy TRANSFER_STRATEGY_UNSPECIFIED =
      TransferStrategy._(
          0, _omitEnumNames ? '' : 'TRANSFER_STRATEGY_UNSPECIFIED');

  /// One presigned PUT request.
  static const TransferStrategy TRANSFER_STRATEGY_SINGLE_PUT =
      TransferStrategy._(
          1, _omitEnumNames ? '' : 'TRANSFER_STRATEGY_SINGLE_PUT');

  /// S3 multipart upload.
  static const TransferStrategy TRANSFER_STRATEGY_MULTIPART =
      TransferStrategy._(
          2, _omitEnumNames ? '' : 'TRANSFER_STRATEGY_MULTIPART');

  static const $core.List<TransferStrategy> values = <TransferStrategy>[
    TRANSFER_STRATEGY_UNSPECIFIED,
    TRANSFER_STRATEGY_SINGLE_PUT,
    TRANSFER_STRATEGY_MULTIPART,
  ];

  static final $core.List<TransferStrategy?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static TransferStrategy? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TransferStrategy._(super.value, super.name);
}

/// EncryptionAlgorithm identifies a supported object encryption envelope.
class EncryptionAlgorithm extends $pb.ProtobufEnum {
  /// No encryption algorithm was selected.
  static const EncryptionAlgorithm ENCRYPTION_ALGORITHM_UNSPECIFIED =
      EncryptionAlgorithm._(
          0, _omitEnumNames ? '' : 'ENCRYPTION_ALGORITHM_UNSPECIFIED');

  /// Store the object without client-side encryption.
  static const EncryptionAlgorithm ENCRYPTION_ALGORITHM_NONE =
      EncryptionAlgorithm._(
          1, _omitEnumNames ? '' : 'ENCRYPTION_ALGORITHM_NONE');

  /// S3 Transfer Encryption Format V1 using AES-256-GCM.
  static const EncryptionAlgorithm ENCRYPTION_ALGORITHM_AES_256_GCM =
      EncryptionAlgorithm._(
          2, _omitEnumNames ? '' : 'ENCRYPTION_ALGORITHM_AES_256_GCM');

  static const $core.List<EncryptionAlgorithm> values = <EncryptionAlgorithm>[
    ENCRYPTION_ALGORITHM_UNSPECIFIED,
    ENCRYPTION_ALGORITHM_NONE,
    ENCRYPTION_ALGORITHM_AES_256_GCM,
  ];

  static final $core.List<EncryptionAlgorithm?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static EncryptionAlgorithm? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const EncryptionAlgorithm._(super.value, super.name);
}

/// HttpMethod is the method required by an opaque presigned capability.
class HttpMethod extends $pb.ProtobufEnum {
  /// No HTTP method was selected.
  static const HttpMethod HTTP_METHOD_UNSPECIFIED =
      HttpMethod._(0, _omitEnumNames ? '' : 'HTTP_METHOD_UNSPECIFIED');

  /// HTTP GET.
  static const HttpMethod HTTP_METHOD_GET =
      HttpMethod._(1, _omitEnumNames ? '' : 'HTTP_METHOD_GET');

  /// HTTP PUT.
  static const HttpMethod HTTP_METHOD_PUT =
      HttpMethod._(2, _omitEnumNames ? '' : 'HTTP_METHOD_PUT');

  static const $core.List<HttpMethod> values = <HttpMethod>[
    HTTP_METHOD_UNSPECIFIED,
    HTTP_METHOD_GET,
    HTTP_METHOD_PUT,
  ];

  static final $core.List<HttpMethod?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static HttpMethod? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HttpMethod._(super.value, super.name);
}

/// RenewalTarget selects which expired capability should be replaced.
class RenewalTarget extends $pb.ProtobufEnum {
  /// No renewal target was selected.
  static const RenewalTarget RENEWAL_TARGET_UNSPECIFIED =
      RenewalTarget._(0, _omitEnumNames ? '' : 'RENEWAL_TARGET_UNSPECIFIED');

  /// The single-PUT capability.
  static const RenewalTarget RENEWAL_TARGET_SINGLE_PUT =
      RenewalTarget._(1, _omitEnumNames ? '' : 'RENEWAL_TARGET_SINGLE_PUT');

  /// One or more multipart part capabilities.
  static const RenewalTarget RENEWAL_TARGET_MULTIPART_PARTS = RenewalTarget._(
      2, _omitEnumNames ? '' : 'RENEWAL_TARGET_MULTIPART_PARTS');

  /// The presigned download capability.
  static const RenewalTarget RENEWAL_TARGET_DOWNLOAD =
      RenewalTarget._(3, _omitEnumNames ? '' : 'RENEWAL_TARGET_DOWNLOAD');

  static const $core.List<RenewalTarget> values = <RenewalTarget>[
    RENEWAL_TARGET_UNSPECIFIED,
    RENEWAL_TARGET_SINGLE_PUT,
    RENEWAL_TARGET_MULTIPART_PARTS,
    RENEWAL_TARGET_DOWNLOAD,
  ];

  static final $core.List<RenewalTarget?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static RenewalTarget? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RenewalTarget._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
