// This is a generated file - do not edit.
//
// Generated from s3transfer/v1/transfer.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:grpc/service_api.dart' as $grpc;
import 'package:protobuf/protobuf.dart' as $pb;

import 'transfer.pb.dart' as $0;

export 'transfer.pb.dart';

/// TransferService authorizes and coordinates direct object-storage transfers.
///
/// File contents never pass through these unary RPCs.
@$pb.GrpcServiceName('s3transfer.v1.TransferService')
class TransferServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  TransferServiceClient(super.channel, {super.options, super.interceptors});

  /// InitializeTransfer authorizes a single PUT or multipart upload.
  $grpc.ResponseFuture<$0.InitializeTransferResponse> initializeTransfer(
    $0.InitializeTransferRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$initializeTransfer, request, options: options);
  }

  /// PresignParts generates a bounded batch of multipart part capabilities.
  $grpc.ResponseFuture<$0.PresignPartsResponse> presignParts(
    $0.PresignPartsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$presignParts, request, options: options);
  }

  /// ListParts resolves which parts were durably accepted.
  $grpc.ResponseFuture<$0.ListPartsResponse> listParts(
    $0.ListPartsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listParts, request, options: options);
  }

  /// CompleteTransfer commits an ordered multipart part manifest.
  $grpc.ResponseFuture<$0.CompleteTransferResponse> completeTransfer(
    $0.CompleteTransferRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$completeTransfer, request, options: options);
  }

  /// AbortTransfer idempotently abandons multipart state.
  $grpc.ResponseFuture<$0.AbortTransferResponse> abortTransfer(
    $0.AbortTransferRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$abortTransfer, request, options: options);
  }

  /// RenewAuthorization replaces expired capabilities without changing the
  /// logical transfer.
  $grpc.ResponseFuture<$0.RenewAuthorizationResponse> renewAuthorization(
    $0.RenewAuthorizationRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$renewAuthorization, request, options: options);
  }

  /// AuthorizeDownload authorizes a direct object-storage GET.
  $grpc.ResponseFuture<$0.AuthorizeDownloadResponse> authorizeDownload(
    $0.AuthorizeDownloadRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$authorizeDownload, request, options: options);
  }

  // method descriptors

  static final _$initializeTransfer = $grpc.ClientMethod<
          $0.InitializeTransferRequest, $0.InitializeTransferResponse>(
      '/s3transfer.v1.TransferService/InitializeTransfer',
      ($0.InitializeTransferRequest value) => value.writeToBuffer(),
      $0.InitializeTransferResponse.fromBuffer);
  static final _$presignParts =
      $grpc.ClientMethod<$0.PresignPartsRequest, $0.PresignPartsResponse>(
          '/s3transfer.v1.TransferService/PresignParts',
          ($0.PresignPartsRequest value) => value.writeToBuffer(),
          $0.PresignPartsResponse.fromBuffer);
  static final _$listParts =
      $grpc.ClientMethod<$0.ListPartsRequest, $0.ListPartsResponse>(
          '/s3transfer.v1.TransferService/ListParts',
          ($0.ListPartsRequest value) => value.writeToBuffer(),
          $0.ListPartsResponse.fromBuffer);
  static final _$completeTransfer = $grpc.ClientMethod<
          $0.CompleteTransferRequest, $0.CompleteTransferResponse>(
      '/s3transfer.v1.TransferService/CompleteTransfer',
      ($0.CompleteTransferRequest value) => value.writeToBuffer(),
      $0.CompleteTransferResponse.fromBuffer);
  static final _$abortTransfer =
      $grpc.ClientMethod<$0.AbortTransferRequest, $0.AbortTransferResponse>(
          '/s3transfer.v1.TransferService/AbortTransfer',
          ($0.AbortTransferRequest value) => value.writeToBuffer(),
          $0.AbortTransferResponse.fromBuffer);
  static final _$renewAuthorization = $grpc.ClientMethod<
          $0.RenewAuthorizationRequest, $0.RenewAuthorizationResponse>(
      '/s3transfer.v1.TransferService/RenewAuthorization',
      ($0.RenewAuthorizationRequest value) => value.writeToBuffer(),
      $0.RenewAuthorizationResponse.fromBuffer);
  static final _$authorizeDownload = $grpc.ClientMethod<
          $0.AuthorizeDownloadRequest, $0.AuthorizeDownloadResponse>(
      '/s3transfer.v1.TransferService/AuthorizeDownload',
      ($0.AuthorizeDownloadRequest value) => value.writeToBuffer(),
      $0.AuthorizeDownloadResponse.fromBuffer);
}

@$pb.GrpcServiceName('s3transfer.v1.TransferService')
abstract class TransferServiceBase extends $grpc.Service {
  $core.String get $name => 's3transfer.v1.TransferService';

  TransferServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.InitializeTransferRequest,
            $0.InitializeTransferResponse>(
        'InitializeTransfer',
        initializeTransfer_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.InitializeTransferRequest.fromBuffer(value),
        ($0.InitializeTransferResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.PresignPartsRequest, $0.PresignPartsResponse>(
            'PresignParts',
            presignParts_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.PresignPartsRequest.fromBuffer(value),
            ($0.PresignPartsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ListPartsRequest, $0.ListPartsResponse>(
        'ListParts',
        listParts_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ListPartsRequest.fromBuffer(value),
        ($0.ListPartsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.CompleteTransferRequest,
            $0.CompleteTransferResponse>(
        'CompleteTransfer',
        completeTransfer_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.CompleteTransferRequest.fromBuffer(value),
        ($0.CompleteTransferResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.AbortTransferRequest, $0.AbortTransferResponse>(
            'AbortTransfer',
            abortTransfer_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.AbortTransferRequest.fromBuffer(value),
            ($0.AbortTransferResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.RenewAuthorizationRequest,
            $0.RenewAuthorizationResponse>(
        'RenewAuthorization',
        renewAuthorization_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.RenewAuthorizationRequest.fromBuffer(value),
        ($0.RenewAuthorizationResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.AuthorizeDownloadRequest,
            $0.AuthorizeDownloadResponse>(
        'AuthorizeDownload',
        authorizeDownload_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.AuthorizeDownloadRequest.fromBuffer(value),
        ($0.AuthorizeDownloadResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.InitializeTransferResponse> initializeTransfer_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.InitializeTransferRequest> $request) async {
    return initializeTransfer($call, await $request);
  }

  $async.Future<$0.InitializeTransferResponse> initializeTransfer(
      $grpc.ServiceCall call, $0.InitializeTransferRequest request);

  $async.Future<$0.PresignPartsResponse> presignParts_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.PresignPartsRequest> $request) async {
    return presignParts($call, await $request);
  }

  $async.Future<$0.PresignPartsResponse> presignParts(
      $grpc.ServiceCall call, $0.PresignPartsRequest request);

  $async.Future<$0.ListPartsResponse> listParts_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ListPartsRequest> $request) async {
    return listParts($call, await $request);
  }

  $async.Future<$0.ListPartsResponse> listParts(
      $grpc.ServiceCall call, $0.ListPartsRequest request);

  $async.Future<$0.CompleteTransferResponse> completeTransfer_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.CompleteTransferRequest> $request) async {
    return completeTransfer($call, await $request);
  }

  $async.Future<$0.CompleteTransferResponse> completeTransfer(
      $grpc.ServiceCall call, $0.CompleteTransferRequest request);

  $async.Future<$0.AbortTransferResponse> abortTransfer_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.AbortTransferRequest> $request) async {
    return abortTransfer($call, await $request);
  }

  $async.Future<$0.AbortTransferResponse> abortTransfer(
      $grpc.ServiceCall call, $0.AbortTransferRequest request);

  $async.Future<$0.RenewAuthorizationResponse> renewAuthorization_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.RenewAuthorizationRequest> $request) async {
    return renewAuthorization($call, await $request);
  }

  $async.Future<$0.RenewAuthorizationResponse> renewAuthorization(
      $grpc.ServiceCall call, $0.RenewAuthorizationRequest request);

  $async.Future<$0.AuthorizeDownloadResponse> authorizeDownload_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.AuthorizeDownloadRequest> $request) async {
    return authorizeDownload($call, await $request);
  }

  $async.Future<$0.AuthorizeDownloadResponse> authorizeDownload(
      $grpc.ServiceCall call, $0.AuthorizeDownloadRequest request);
}
