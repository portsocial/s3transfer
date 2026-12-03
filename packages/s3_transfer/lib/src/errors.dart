/// Base error for public S3 transfer failures.
sealed class S3TransferException implements Exception {
  const S3TransferException._(
    this.code, {
    required this.message,
    this.cause,
    this.stackTrace,
  });

  /// Stable machine-readable error category.
  final String code;

  /// Safe human-readable description.
  final String message;

  /// Original diagnostic cause. It is deliberately not rendered by [toString].
  final Object? cause;

  /// Original diagnostic stack when available.
  final StackTrace? stackTrace;

  @override
  String toString() => '$runtimeType($code): $message';
}

final class S3TransferConfigurationException extends S3TransferException {
  const S3TransferConfigurationException(
    String message, {
    super.cause,
    super.stackTrace,
  }) : super._('configuration_error', message: message);
}

final class S3TransferAuthorizationException extends S3TransferException {
  const S3TransferAuthorizationException(
    String message, {
    super.cause,
    super.stackTrace,
  }) : super._('authorization_error', message: message);
}

final class S3TransferTransportException extends S3TransferException {
  const S3TransferTransportException(
    String message, {
    super.cause,
    super.stackTrace,
    this.statusCode,
    this.retryAfter,
  }) : super._('transport_error', message: message);

  final int? statusCode;
  final Duration? retryAfter;
}

final class S3TransferSourceException extends S3TransferException {
  const S3TransferSourceException(
    String message, {
    super.cause,
    super.stackTrace,
  }) : super._('source_error', message: message);
}

final class S3TransferDestinationException extends S3TransferException {
  const S3TransferDestinationException(
    String message, {
    super.cause,
    super.stackTrace,
  }) : super._('destination_error', message: message);
}

final class S3TransferEncryptionException extends S3TransferException {
  const S3TransferEncryptionException(
    String message, {
    super.cause,
    super.stackTrace,
  }) : super._('encryption_error', message: message);
}

final class S3TransferCancelledException extends S3TransferException {
  const S3TransferCancelledException({
    super.message = 'transfer was cancelled',
    super.cause,
    super.stackTrace,
  }) : super._('cancelled');
}

final class S3TransferCapacityException extends S3TransferException {
  const S3TransferCapacityException(
    String message, {
    super.cause,
    super.stackTrace,
  }) : super._('capacity_error', message: message);
}

final class S3TransferCleanupException extends S3TransferException {
  const S3TransferCleanupException(
    String message, {
    super.cause,
    super.stackTrace,
  }) : super._('cleanup_error', message: message);
}
