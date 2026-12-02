// This is a generated file - do not edit.
//
// Generated from s3transfer/v1/transfer.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use transferStrategyDescriptor instead')
const TransferStrategy$json = {
  '1': 'TransferStrategy',
  '2': [
    {'1': 'TRANSFER_STRATEGY_UNSPECIFIED', '2': 0},
    {'1': 'TRANSFER_STRATEGY_SINGLE_PUT', '2': 1},
    {'1': 'TRANSFER_STRATEGY_MULTIPART', '2': 2},
  ],
};

/// Descriptor for `TransferStrategy`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List transferStrategyDescriptor = $convert.base64Decode(
    'ChBUcmFuc2ZlclN0cmF0ZWd5EiEKHVRSQU5TRkVSX1NUUkFURUdZX1VOU1BFQ0lGSUVEEAASIA'
    'ocVFJBTlNGRVJfU1RSQVRFR1lfU0lOR0xFX1BVVBABEh8KG1RSQU5TRkVSX1NUUkFURUdZX01V'
    'TFRJUEFSVBAC');

@$core.Deprecated('Use encryptionAlgorithmDescriptor instead')
const EncryptionAlgorithm$json = {
  '1': 'EncryptionAlgorithm',
  '2': [
    {'1': 'ENCRYPTION_ALGORITHM_UNSPECIFIED', '2': 0},
    {'1': 'ENCRYPTION_ALGORITHM_NONE', '2': 1},
    {'1': 'ENCRYPTION_ALGORITHM_AES_256_GCM', '2': 2},
  ],
};

/// Descriptor for `EncryptionAlgorithm`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List encryptionAlgorithmDescriptor = $convert.base64Decode(
    'ChNFbmNyeXB0aW9uQWxnb3JpdGhtEiQKIEVOQ1JZUFRJT05fQUxHT1JJVEhNX1VOU1BFQ0lGSU'
    'VEEAASHQoZRU5DUllQVElPTl9BTEdPUklUSE1fTk9ORRABEiQKIEVOQ1JZUFRJT05fQUxHT1JJ'
    'VEhNX0FFU18yNTZfR0NNEAI=');

@$core.Deprecated('Use httpMethodDescriptor instead')
const HttpMethod$json = {
  '1': 'HttpMethod',
  '2': [
    {'1': 'HTTP_METHOD_UNSPECIFIED', '2': 0},
    {'1': 'HTTP_METHOD_GET', '2': 1},
    {'1': 'HTTP_METHOD_PUT', '2': 2},
  ],
};

/// Descriptor for `HttpMethod`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List httpMethodDescriptor = $convert.base64Decode(
    'CgpIdHRwTWV0aG9kEhsKF0hUVFBfTUVUSE9EX1VOU1BFQ0lGSUVEEAASEwoPSFRUUF9NRVRIT0'
    'RfR0VUEAESEwoPSFRUUF9NRVRIT0RfUFVUEAI=');

@$core.Deprecated('Use renewalTargetDescriptor instead')
const RenewalTarget$json = {
  '1': 'RenewalTarget',
  '2': [
    {'1': 'RENEWAL_TARGET_UNSPECIFIED', '2': 0},
    {'1': 'RENEWAL_TARGET_SINGLE_PUT', '2': 1},
    {'1': 'RENEWAL_TARGET_MULTIPART_PARTS', '2': 2},
    {'1': 'RENEWAL_TARGET_DOWNLOAD', '2': 3},
  ],
};

/// Descriptor for `RenewalTarget`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List renewalTargetDescriptor = $convert.base64Decode(
    'Cg1SZW5ld2FsVGFyZ2V0Eh4KGlJFTkVXQUxfVEFSR0VUX1VOU1BFQ0lGSUVEEAASHQoZUkVORV'
    'dBTF9UQVJHRVRfU0lOR0xFX1BVVBABEiIKHlJFTkVXQUxfVEFSR0VUX01VTFRJUEFSVF9QQVJU'
    'UxACEhsKF1JFTkVXQUxfVEFSR0VUX0RPV05MT0FEEAM=');

@$core.Deprecated('Use httpHeaderDescriptor instead')
const HttpHeader$json = {
  '1': 'HttpHeader',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'name'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'value'},
  ],
};

/// Descriptor for `HttpHeader`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List httpHeaderDescriptor = $convert.base64Decode(
    'CgpIdHRwSGVhZGVyEj0KBG5hbWUYASABKAlCKbpIJnIkEAEYgAIyHV5bISMkJSYnKisuXl9gfH'
    '4wLTlBLVphLXotXSskUgRuYW1lEiMKBXZhbHVlGAIgASgJQg26SApyCBABGIBAwAECUgV2YWx1'
    'ZQ==');

@$core.Deprecated('Use signedRequestDescriptor instead')
const SignedRequest$json = {
  '1': 'SignedRequest',
  '2': [
    {'1': 'url', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'url'},
    {
      '1': 'method',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.s3transfer.v1.HttpMethod',
      '8': {},
      '10': 'method'
    },
    {
      '1': 'headers',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.s3transfer.v1.HttpHeader',
      '8': {},
      '10': 'headers'
    },
    {
      '1': 'expires_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '8': {},
      '10': 'expiresAt'
    },
  ],
};

/// Descriptor for `SignedRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List signedRequestDescriptor = $convert.base64Decode(
    'Cg1TaWduZWRSZXF1ZXN0Eh4KA3VybBgBIAEoCUIMukgJcgcYgIABiAEBUgN1cmwSPQoGbWV0aG'
    '9kGAIgASgOMhkuczN0cmFuc2Zlci52MS5IdHRwTWV0aG9kQgq6SAeCAQQQASAAUgZtZXRob2QS'
    'PQoHaGVhZGVycxgDIAMoCzIZLnMzdHJhbnNmZXIudjEuSHR0cEhlYWRlckIIukgFkgECEEBSB2'
    'hlYWRlcnMSQQoKZXhwaXJlc19hdBgEIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBC'
    'BrpIA8gBAVIJZXhwaXJlc0F0');

@$core.Deprecated('Use encryptionAuthorizationDescriptor instead')
const EncryptionAuthorization$json = {
  '1': 'EncryptionAuthorization',
  '2': [
    {
      '1': 'algorithm',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.s3transfer.v1.EncryptionAlgorithm',
      '8': {},
      '10': 'algorithm'
    },
    {'1': 'key', '3': 2, '4': 1, '5': 12, '8': {}, '10': 'key'},
    {'1': 'context_id', '3': 3, '4': 1, '5': 12, '8': {}, '10': 'contextId'},
    {'1': 'chunk_size', '3': 4, '4': 1, '5': 13, '8': {}, '10': 'chunkSize'},
  ],
};

/// Descriptor for `EncryptionAuthorization`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List encryptionAuthorizationDescriptor = $convert.base64Decode(
    'ChdFbmNyeXB0aW9uQXV0aG9yaXphdGlvbhJMCglhbGdvcml0aG0YASABKA4yIi5zM3RyYW5zZm'
    'VyLnYxLkVuY3J5cHRpb25BbGdvcml0aG1CCrpIB4IBBBABIABSCWFsZ29yaXRobRIZCgNrZXkY'
    'AiABKAxCB7pIBHoCaCBSA2tleRImCgpjb250ZXh0X2lkGAMgASgMQge6SAR6AmgQUgljb250ZX'
    'h0SWQSKgoKY2h1bmtfc2l6ZRgEIAEoDUILukgIKgYYgIBAKAFSCWNodW5rU2l6ZQ==');

@$core.Deprecated('Use initializeTransferRequestDescriptor instead')
const InitializeTransferRequest$json = {
  '1': 'InitializeTransferRequest',
  '2': [
    {
      '1': 'client_transfer_id',
      '3': 1,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'clientTransferId'
    },
    {'1': 'object_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'objectId'},
    {
      '1': 'plaintext_size',
      '3': 3,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'plaintextSize',
      '17': true
    },
    {'1': 'content_type', '3': 4, '4': 1, '5': 9, '8': {}, '10': 'contentType'},
    {
      '1': 'encryption_algorithm',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.s3transfer.v1.EncryptionAlgorithm',
      '8': {},
      '10': 'encryptionAlgorithm'
    },
    {
      '1': 'preferred_part_size',
      '3': 6,
      '4': 1,
      '5': 4,
      '10': 'preferredPartSize'
    },
    {
      '1': 'maximum_part_count',
      '3': 7,
      '4': 1,
      '5': 13,
      '8': {},
      '10': 'maximumPartCount'
    },
  ],
  '8': [
    {'1': '_plaintext_size'},
  ],
};

/// Descriptor for `InitializeTransferRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List initializeTransferRequestDescriptor = $convert.base64Decode(
    'ChlJbml0aWFsaXplVHJhbnNmZXJSZXF1ZXN0EjgKEmNsaWVudF90cmFuc2Zlcl9pZBgBIAEoCU'
    'IKukgHcgUQARjIAVIQY2xpZW50VHJhbnNmZXJJZBInCglvYmplY3RfaWQYAiABKAlCCrpIB3IF'
    'EAEYgAhSCG9iamVjdElkEioKDnBsYWludGV4dF9zaXplGAMgASgESABSDXBsYWludGV4dFNpem'
    'WIAQESKwoMY29udGVudF90eXBlGAQgASgJQgi6SAVyAyiACFILY29udGVudFR5cGUSYQoUZW5j'
    'cnlwdGlvbl9hbGdvcml0aG0YBSABKA4yIi5zM3RyYW5zZmVyLnYxLkVuY3J5cHRpb25BbGdvcm'
    'l0aG1CCrpIB4IBBBABIABSE2VuY3J5cHRpb25BbGdvcml0aG0SLgoTcHJlZmVycmVkX3BhcnRf'
    'c2l6ZRgGIAEoBFIRcHJlZmVycmVkUGFydFNpemUSNgoSbWF4aW11bV9wYXJ0X2NvdW50GAcgAS'
    'gNQgi6SAUqAxiQTlIQbWF4aW11bVBhcnRDb3VudEIRCg9fcGxhaW50ZXh0X3NpemU=');

@$core.Deprecated('Use uploadPartAuthorizationDescriptor instead')
const UploadPartAuthorization$json = {
  '1': 'UploadPartAuthorization',
  '2': [
    {'1': 'part_number', '3': 1, '4': 1, '5': 13, '8': {}, '10': 'partNumber'},
    {
      '1': 'request',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.SignedRequest',
      '8': {},
      '10': 'request'
    },
  ],
};

/// Descriptor for `UploadPartAuthorization`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List uploadPartAuthorizationDescriptor = $convert.base64Decode(
    'ChdVcGxvYWRQYXJ0QXV0aG9yaXphdGlvbhIrCgtwYXJ0X251bWJlchgBIAEoDUIKukgHKgUYkE'
    '4oAVIKcGFydE51bWJlchI+CgdyZXF1ZXN0GAIgASgLMhwuczN0cmFuc2Zlci52MS5TaWduZWRS'
    'ZXF1ZXN0Qga6SAPIAQFSB3JlcXVlc3Q=');

@$core.Deprecated('Use singlePutAuthorizationDescriptor instead')
const SinglePutAuthorization$json = {
  '1': 'SinglePutAuthorization',
  '2': [
    {
      '1': 'request',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.SignedRequest',
      '8': {},
      '10': 'request'
    },
  ],
};

/// Descriptor for `SinglePutAuthorization`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List singlePutAuthorizationDescriptor =
    $convert.base64Decode(
        'ChZTaW5nbGVQdXRBdXRob3JpemF0aW9uEj4KB3JlcXVlc3QYASABKAsyHC5zM3RyYW5zZmVyLn'
        'YxLlNpZ25lZFJlcXVlc3RCBrpIA8gBAVIHcmVxdWVzdA==');

@$core.Deprecated('Use multipartAuthorizationDescriptor instead')
const MultipartAuthorization$json = {
  '1': 'MultipartAuthorization',
  '2': [
    {'1': 'upload_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'uploadId'},
    {'1': 'part_size', '3': 2, '4': 1, '5': 4, '8': {}, '10': 'partSize'},
    {
      '1': 'maximum_part_count',
      '3': 3,
      '4': 1,
      '5': 13,
      '8': {},
      '10': 'maximumPartCount'
    },
    {
      '1': 'initial_parts',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.s3transfer.v1.UploadPartAuthorization',
      '8': {},
      '10': 'initialParts'
    },
  ],
};

/// Descriptor for `MultipartAuthorization`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List multipartAuthorizationDescriptor = $convert.base64Decode(
    'ChZNdWx0aXBhcnRBdXRob3JpemF0aW9uEicKCXVwbG9hZF9pZBgBIAEoCUIKukgHcgUQARiAEF'
    'IIdXBsb2FkSWQSJwoJcGFydF9zaXplGAIgASgEQgq6SAcyBSiAgMACUghwYXJ0U2l6ZRI4ChJt'
    'YXhpbXVtX3BhcnRfY291bnQYAyABKA1CCrpIByoFGJBOKAFSEG1heGltdW1QYXJ0Q291bnQSVg'
    'oNaW5pdGlhbF9wYXJ0cxgEIAMoCzImLnMzdHJhbnNmZXIudjEuVXBsb2FkUGFydEF1dGhvcml6'
    'YXRpb25CCbpIBpIBAxDoB1IMaW5pdGlhbFBhcnRz');

@$core.Deprecated('Use initializeTransferResponseDescriptor instead')
const InitializeTransferResponse$json = {
  '1': 'InitializeTransferResponse',
  '2': [
    {'1': 'transfer_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'transferId'},
    {'1': 'object_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'objectId'},
    {
      '1': 'strategy',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.s3transfer.v1.TransferStrategy',
      '8': {},
      '10': 'strategy'
    },
    {
      '1': 'single_put',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.SinglePutAuthorization',
      '9': 0,
      '10': 'singlePut'
    },
    {
      '1': 'multipart',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.MultipartAuthorization',
      '9': 0,
      '10': 'multipart'
    },
    {
      '1': 'encryption',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.EncryptionAuthorization',
      '10': 'encryption'
    },
  ],
  '7': {},
  '8': [
    {'1': 'authorization'},
  ],
};

/// Descriptor for `InitializeTransferResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List initializeTransferResponseDescriptor = $convert.base64Decode(
    'ChpJbml0aWFsaXplVHJhbnNmZXJSZXNwb25zZRIrCgt0cmFuc2Zlcl9pZBgBIAEoCUIKukgHcg'
    'UQARjIAVIKdHJhbnNmZXJJZBInCglvYmplY3RfaWQYAiABKAlCCrpIB3IFEAEYgAhSCG9iamVj'
    'dElkEkcKCHN0cmF0ZWd5GAMgASgOMh8uczN0cmFuc2Zlci52MS5UcmFuc2ZlclN0cmF0ZWd5Qg'
    'q6SAeCAQQQASAAUghzdHJhdGVneRJGCgpzaW5nbGVfcHV0GAQgASgLMiUuczN0cmFuc2Zlci52'
    'MS5TaW5nbGVQdXRBdXRob3JpemF0aW9uSABSCXNpbmdsZVB1dBJFCgltdWx0aXBhcnQYBSABKA'
    'syJS5zM3RyYW5zZmVyLnYxLk11bHRpcGFydEF1dGhvcml6YXRpb25IAFIJbXVsdGlwYXJ0EkYK'
    'CmVuY3J5cHRpb24YBiABKAsyJi5zM3RyYW5zZmVyLnYxLkVuY3J5cHRpb25BdXRob3JpemF0aW'
    '9uUgplbmNyeXB0aW9uOh66SBsiGQoKc2luZ2xlX3B1dAoJbXVsdGlwYXJ0EAFCDwoNYXV0aG9y'
    'aXphdGlvbg==');

@$core.Deprecated('Use presignPartsRequestDescriptor instead')
const PresignPartsRequest$json = {
  '1': 'PresignPartsRequest',
  '2': [
    {'1': 'transfer_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'transferId'},
    {
      '1': 'part_numbers',
      '3': 2,
      '4': 3,
      '5': 13,
      '8': {},
      '10': 'partNumbers'
    },
  ],
};

/// Descriptor for `PresignPartsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presignPartsRequestDescriptor = $convert.base64Decode(
    'ChNQcmVzaWduUGFydHNSZXF1ZXN0EisKC3RyYW5zZmVyX2lkGAEgASgJQgq6SAdyBRABGMgBUg'
    'p0cmFuc2ZlcklkEjcKDHBhcnRfbnVtYmVycxgCIAMoDUIUukgRkgEOCAEQ6AciByoFGJBOKAFS'
    'C3BhcnROdW1iZXJz');

@$core.Deprecated('Use presignPartsResponseDescriptor instead')
const PresignPartsResponse$json = {
  '1': 'PresignPartsResponse',
  '2': [
    {
      '1': 'parts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.s3transfer.v1.UploadPartAuthorization',
      '8': {},
      '10': 'parts'
    },
  ],
};

/// Descriptor for `PresignPartsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presignPartsResponseDescriptor = $convert.base64Decode(
    'ChRQcmVzaWduUGFydHNSZXNwb25zZRJJCgVwYXJ0cxgBIAMoCzImLnMzdHJhbnNmZXIudjEuVX'
    'Bsb2FkUGFydEF1dGhvcml6YXRpb25CC7pICJIBBQgBEOgHUgVwYXJ0cw==');

@$core.Deprecated('Use listPartsRequestDescriptor instead')
const ListPartsRequest$json = {
  '1': 'ListPartsRequest',
  '2': [
    {'1': 'transfer_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'transferId'},
  ],
};

/// Descriptor for `ListPartsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPartsRequestDescriptor = $convert.base64Decode(
    'ChBMaXN0UGFydHNSZXF1ZXN0EisKC3RyYW5zZmVyX2lkGAEgASgJQgq6SAdyBRABGMgBUgp0cm'
    'Fuc2Zlcklk');

@$core.Deprecated('Use uploadedPartDescriptor instead')
const UploadedPart$json = {
  '1': 'UploadedPart',
  '2': [
    {'1': 'part_number', '3': 1, '4': 1, '5': 13, '8': {}, '10': 'partNumber'},
    {'1': 'etag', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'etag'},
    {'1': 'size', '3': 3, '4': 1, '5': 4, '10': 'size'},
  ],
};

/// Descriptor for `UploadedPart`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List uploadedPartDescriptor = $convert.base64Decode(
    'CgxVcGxvYWRlZFBhcnQSKwoLcGFydF9udW1iZXIYASABKA1CCrpIByoFGJBOKAFSCnBhcnROdW'
    '1iZXISHgoEZXRhZxgCIAEoCUIKukgHcgUQASiAQFIEZXRhZxISCgRzaXplGAMgASgEUgRzaXpl');

@$core.Deprecated('Use listPartsResponseDescriptor instead')
const ListPartsResponse$json = {
  '1': 'ListPartsResponse',
  '2': [
    {
      '1': 'parts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.s3transfer.v1.UploadedPart',
      '8': {},
      '10': 'parts'
    },
  ],
};

/// Descriptor for `ListPartsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPartsResponseDescriptor = $convert.base64Decode(
    'ChFMaXN0UGFydHNSZXNwb25zZRI8CgVwYXJ0cxgBIAMoCzIbLnMzdHJhbnNmZXIudjEuVXBsb2'
    'FkZWRQYXJ0Qgm6SAaSAQMQkE5SBXBhcnRz');

@$core.Deprecated('Use completeTransferRequestDescriptor instead')
const CompleteTransferRequest$json = {
  '1': 'CompleteTransferRequest',
  '2': [
    {'1': 'transfer_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'transferId'},
    {
      '1': 'parts',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.s3transfer.v1.UploadedPart',
      '8': {},
      '10': 'parts'
    },
  ],
};

/// Descriptor for `CompleteTransferRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List completeTransferRequestDescriptor = $convert.base64Decode(
    'ChdDb21wbGV0ZVRyYW5zZmVyUmVxdWVzdBIrCgt0cmFuc2Zlcl9pZBgBIAEoCUIKukgHcgUQAR'
    'jIAVIKdHJhbnNmZXJJZBI+CgVwYXJ0cxgCIAMoCzIbLnMzdHJhbnNmZXIudjEuVXBsb2FkZWRQ'
    'YXJ0Qgu6SAiSAQUIARCQTlIFcGFydHM=');

@$core.Deprecated('Use completeTransferResponseDescriptor instead')
const CompleteTransferResponse$json = {
  '1': 'CompleteTransferResponse',
  '2': [
    {'1': 'object_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'objectId'},
    {'1': 'version_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'versionId'},
    {'1': 'etag', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'etag'},
  ],
};

/// Descriptor for `CompleteTransferResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List completeTransferResponseDescriptor = $convert.base64Decode(
    'ChhDb21wbGV0ZVRyYW5zZmVyUmVzcG9uc2USJwoJb2JqZWN0X2lkGAEgASgJQgq6SAdyBRABGI'
    'AIUghvYmplY3RJZBInCgp2ZXJzaW9uX2lkGAIgASgJQgi6SAVyAxiAEFIJdmVyc2lvbklkEhwK'
    'BGV0YWcYAyABKAlCCLpIBXIDKIBAUgRldGFn');

@$core.Deprecated('Use abortTransferRequestDescriptor instead')
const AbortTransferRequest$json = {
  '1': 'AbortTransferRequest',
  '2': [
    {'1': 'transfer_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'transferId'},
  ],
};

/// Descriptor for `AbortTransferRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List abortTransferRequestDescriptor = $convert.base64Decode(
    'ChRBYm9ydFRyYW5zZmVyUmVxdWVzdBIrCgt0cmFuc2Zlcl9pZBgBIAEoCUIKukgHcgUQARjIAV'
    'IKdHJhbnNmZXJJZA==');

@$core.Deprecated('Use abortTransferResponseDescriptor instead')
const AbortTransferResponse$json = {
  '1': 'AbortTransferResponse',
  '2': [
    {'1': 'aborted', '3': 1, '4': 1, '5': 8, '10': 'aborted'},
  ],
};

/// Descriptor for `AbortTransferResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List abortTransferResponseDescriptor =
    $convert.base64Decode(
        'ChVBYm9ydFRyYW5zZmVyUmVzcG9uc2USGAoHYWJvcnRlZBgBIAEoCFIHYWJvcnRlZA==');

@$core.Deprecated('Use renewAuthorizationRequestDescriptor instead')
const RenewAuthorizationRequest$json = {
  '1': 'RenewAuthorizationRequest',
  '2': [
    {'1': 'transfer_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'transferId'},
    {
      '1': 'target',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.s3transfer.v1.RenewalTarget',
      '8': {},
      '10': 'target'
    },
    {
      '1': 'part_numbers',
      '3': 3,
      '4': 3,
      '5': 13,
      '8': {},
      '10': 'partNumbers'
    },
  ],
};

/// Descriptor for `RenewAuthorizationRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renewAuthorizationRequestDescriptor = $convert.base64Decode(
    'ChlSZW5ld0F1dGhvcml6YXRpb25SZXF1ZXN0EisKC3RyYW5zZmVyX2lkGAEgASgJQgq6SAdyBR'
    'ABGMgBUgp0cmFuc2ZlcklkEkAKBnRhcmdldBgCIAEoDjIcLnMzdHJhbnNmZXIudjEuUmVuZXdh'
    'bFRhcmdldEIKukgHggEEEAEgAFIGdGFyZ2V0EjUKDHBhcnRfbnVtYmVycxgDIAMoDUISukgPkg'
    'EMEOgHIgcqBRiQTigBUgtwYXJ0TnVtYmVycw==');

@$core.Deprecated('Use renewAuthorizationResponseDescriptor instead')
const RenewAuthorizationResponse$json = {
  '1': 'RenewAuthorizationResponse',
  '2': [
    {'1': 'transfer_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'transferId'},
    {
      '1': 'request',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.SignedRequest',
      '9': 0,
      '10': 'request'
    },
    {
      '1': 'parts',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.PresignPartsResponse',
      '9': 0,
      '10': 'parts'
    },
  ],
  '7': {},
  '8': [
    {'1': 'authorization'},
  ],
};

/// Descriptor for `RenewAuthorizationResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renewAuthorizationResponseDescriptor = $convert.base64Decode(
    'ChpSZW5ld0F1dGhvcml6YXRpb25SZXNwb25zZRIrCgt0cmFuc2Zlcl9pZBgBIAEoCUIKukgHcg'
    'UQARjIAVIKdHJhbnNmZXJJZBI4CgdyZXF1ZXN0GAIgASgLMhwuczN0cmFuc2Zlci52MS5TaWdu'
    'ZWRSZXF1ZXN0SABSB3JlcXVlc3QSOwoFcGFydHMYAyABKAsyIy5zM3RyYW5zZmVyLnYxLlByZX'
    'NpZ25QYXJ0c1Jlc3BvbnNlSABSBXBhcnRzOhe6SBQiEgoHcmVxdWVzdAoFcGFydHMQAUIPCg1h'
    'dXRob3JpemF0aW9u');

@$core.Deprecated('Use authorizeDownloadRequestDescriptor instead')
const AuthorizeDownloadRequest$json = {
  '1': 'AuthorizeDownloadRequest',
  '2': [
    {'1': 'object_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'objectId'},
    {'1': 'version_id', '3': 2, '4': 1, '5': 9, '8': {}, '10': 'versionId'},
    {
      '1': 'range_start',
      '3': 3,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'rangeStart',
      '17': true
    },
    {
      '1': 'range_end',
      '3': 4,
      '4': 1,
      '5': 4,
      '9': 1,
      '10': 'rangeEnd',
      '17': true
    },
    {
      '1': 'client_transfer_id',
      '3': 5,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'clientTransferId'
    },
  ],
  '8': [
    {'1': '_range_start'},
    {'1': '_range_end'},
  ],
};

/// Descriptor for `AuthorizeDownloadRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List authorizeDownloadRequestDescriptor = $convert.base64Decode(
    'ChhBdXRob3JpemVEb3dubG9hZFJlcXVlc3QSJwoJb2JqZWN0X2lkGAEgASgJQgq6SAdyBRABGI'
    'AIUghvYmplY3RJZBInCgp2ZXJzaW9uX2lkGAIgASgJQgi6SAVyAxiAEFIJdmVyc2lvbklkEiQK'
    'C3JhbmdlX3N0YXJ0GAMgASgESABSCnJhbmdlU3RhcnSIAQESIAoJcmFuZ2VfZW5kGAQgASgESA'
    'FSCHJhbmdlRW5kiAEBEjgKEmNsaWVudF90cmFuc2Zlcl9pZBgFIAEoCUIKukgHcgUQARjIAVIQ'
    'Y2xpZW50VHJhbnNmZXJJZEIOCgxfcmFuZ2Vfc3RhcnRCDAoKX3JhbmdlX2VuZA==');

@$core.Deprecated('Use authorizeDownloadResponseDescriptor instead')
const AuthorizeDownloadResponse$json = {
  '1': 'AuthorizeDownloadResponse',
  '2': [
    {'1': 'transfer_id', '3': 1, '4': 1, '5': 9, '8': {}, '10': 'transferId'},
    {
      '1': 'request',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.SignedRequest',
      '8': {},
      '10': 'request'
    },
    {
      '1': 'encryption',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.s3transfer.v1.EncryptionAuthorization',
      '10': 'encryption'
    },
    {
      '1': 'object_size',
      '3': 4,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'objectSize',
      '17': true
    },
    {'1': 'version_id', '3': 5, '4': 1, '5': 9, '8': {}, '10': 'versionId'},
  ],
  '8': [
    {'1': '_object_size'},
  ],
};

/// Descriptor for `AuthorizeDownloadResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List authorizeDownloadResponseDescriptor = $convert.base64Decode(
    'ChlBdXRob3JpemVEb3dubG9hZFJlc3BvbnNlEisKC3RyYW5zZmVyX2lkGAEgASgJQgq6SAdyBR'
    'ABGMgBUgp0cmFuc2ZlcklkEj4KB3JlcXVlc3QYAiABKAsyHC5zM3RyYW5zZmVyLnYxLlNpZ25l'
    'ZFJlcXVlc3RCBrpIA8gBAVIHcmVxdWVzdBJGCgplbmNyeXB0aW9uGAMgASgLMiYuczN0cmFuc2'
    'Zlci52MS5FbmNyeXB0aW9uQXV0aG9yaXphdGlvblIKZW5jcnlwdGlvbhIkCgtvYmplY3Rfc2l6'
    'ZRgEIAEoBEgAUgpvYmplY3RTaXpliAEBEicKCnZlcnNpb25faWQYBSABKAlCCLpIBXIDGIAQUg'
    'l2ZXJzaW9uSWRCDgoMX29iamVjdF9zaXpl');
