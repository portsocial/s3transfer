import 'models.dart';

sealed class TransferEvent {
  const TransferEvent(this.transferId);

  final String transferId;
}

final class TransferStateEvent extends TransferEvent {
  const TransferStateEvent(super.transferId, this.state);

  final TransferState state;
}

final class TransferProgressEvent extends TransferEvent {
  const TransferProgressEvent(super.transferId, this.progress);

  final TransferProgress progress;
}

/// Public lifecycle handle for one scheduled transfer.
abstract interface class TransferHandle {
  String get transferId;

  TransferState get state;

  Stream<TransferState> get states;

  Stream<TransferProgress> get progress;

  Stream<TransferEvent> get events;

  Future<TransferResult> get result;

  Future<void> pause();

  Future<void> resume();

  Future<void> cancel();
}
