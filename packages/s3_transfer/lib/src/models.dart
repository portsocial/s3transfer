import 'dart:math';

import 'package:meta/meta.dart';

enum TransferDirection { upload, download }

enum TransferState {
  queued,
  preparing,
  authorizing,
  transferring,
  pausing,
  paused,
  retrying,
  finalizing,
  completed,
  cancelling,
  cancelled,
  failed,
}

enum TransferPriority { low, normal, high }

@immutable
final class TransferProgress {
  const TransferProgress({
    this.processedBytes = 0,
    this.networkBytes = 0,
    this.committedBytes = 0,
    this.totalBytes,
    this.currentBytesPerSecond = 0,
    this.smoothedBytesPerSecond = 0,
    this.retryCount = 0,
    this.activePartCount = 0,
  }) : assert(processedBytes >= 0),
       assert(networkBytes >= 0),
       assert(committedBytes >= 0),
       assert(retryCount >= 0),
       assert(activePartCount >= 0);

  final int processedBytes;
  final int networkBytes;
  final int committedBytes;
  final int? totalBytes;
  final double currentBytesPerSecond;
  final double smoothedBytesPerSecond;
  final int retryCount;
  final int activePartCount;

  bool get isIndeterminate => totalBytes == null;

  double? get fraction {
    final total = totalBytes;
    if (total == null) {
      return null;
    }
    if (total == 0) {
      return 1;
    }
    return (committedBytes / total).clamp(0, 1);
  }

  int? get percent {
    final value = fraction;
    return value == null ? null : (value * 100).round();
  }
}

@immutable
final class TransferResult {
  const TransferResult({
    required this.transferId,
    required this.direction,
    required this.objectId,
    required this.bytesTransferred,
    required this.encrypted,
    this.versionId,
    this.etag,
  });

  final String transferId;
  final TransferDirection direction;
  final String objectId;
  final int bytesTransferred;
  final bool encrypted;
  final String? versionId;
  final String? etag;
}

@immutable
final class TransferOptions {
  const TransferOptions({
    this.multipartThreshold = 32 * 1024 * 1024,
    this.preferredPartSize = 16 * 1024 * 1024,
    this.maxConcurrentPartsPerTransfer = 4,
    this.maxConcurrentTransfers = 3,
    this.maxConcurrentRequests = 8,
    this.maxBufferedBytes = 128 * 1024 * 1024,
    this.progressInterval = const Duration(milliseconds: 100),
    this.retryPolicy = const RetryPolicy(),
  }) : assert(multipartThreshold >= 0),
       assert(preferredPartSize > 0),
       assert(maxConcurrentPartsPerTransfer > 0),
       assert(maxConcurrentTransfers > 0),
       assert(maxConcurrentRequests > 0),
       assert(maxBufferedBytes > 0);

  final int multipartThreshold;
  final int preferredPartSize;
  final int maxConcurrentPartsPerTransfer;
  final int maxConcurrentTransfers;
  final int maxConcurrentRequests;
  final int maxBufferedBytes;
  final Duration progressInterval;
  final RetryPolicy retryPolicy;
}

@immutable
final class RetryPolicy {
  const RetryPolicy({
    this.maxAttempts = 3,
    this.baseDelay = const Duration(milliseconds: 200),
    this.maxDelay = const Duration(seconds: 5),
    this.jitterRatio = 0.2,
  }) : assert(maxAttempts > 0),
       assert(jitterRatio >= 0 && jitterRatio <= 1);

  final int maxAttempts;
  final Duration baseDelay;
  final Duration maxDelay;
  final double jitterRatio;

  Duration delayFor(int attempt, {Random? random}) {
    var milliseconds = baseDelay.inMilliseconds * (1 << (attempt - 1));
    if (milliseconds > maxDelay.inMilliseconds) {
      milliseconds = maxDelay.inMilliseconds;
    }
    final randomizer = random ?? Random();
    final jitter =
        (randomizer.nextDouble() * 2 - 1) * jitterRatio * milliseconds;
    return Duration(
      milliseconds: (milliseconds + jitter)
          .clamp(0, maxDelay.inMilliseconds)
          .round(),
    );
  }
}
