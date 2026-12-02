import 'dart:async';

import 'errors.dart';

final class TransferCancellationToken {
  TransferCancellationToken();

  final Completer<void> _cancelled = Completer<void>();
  final Set<void Function()> _listeners = <void Function()>{};
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (_isCancelled) {
      return;
    }
    _isCancelled = true;
    for (final listener in _listeners.toList(growable: false)) {
      listener();
    }
    _cancelled.complete();
  }

  void throwIfCancelled() {
    if (_isCancelled) {
      throw const S3TransferCancelledException();
    }
  }

  void addListener(void Function() listener) {
    if (_isCancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

Stream<List<int>> makeCancellableStream(
  Stream<List<int>> source,
  TransferCancellationToken? token,
) {
  if (token == null) {
    return source;
  }
  final controller = StreamController<List<int>>(sync: true);
  StreamSubscription<List<int>>? subscription;
  var closed = false;
  void Function()? cancellationListener;

  Future<void> close() async {
    if (closed) {
      return;
    }
    closed = true;
    final listener = cancellationListener;
    if (listener != null) {
      token.removeListener(listener);
    }
    await controller.close();
  }

  Future<void> cancelSource() async {
    if (closed) {
      return;
    }
    final cancellation = subscription?.cancel();
    if (cancellation != null) {
      unawaited(cancellation);
    }
    controller.addError(const S3TransferCancelledException());
    await close();
  }

  controller.onListen = () {
    if (token.isCancelled) {
      unawaited(cancelSource());
      return;
    }
    subscription = source.listen(
      controller.add,
      onError: controller.addError,
      onDone: () => unawaited(close()),
      cancelOnError: true,
    );
    cancellationListener = () => unawaited(cancelSource());
    token.addListener(cancellationListener!);
  };
  controller.onCancel = () async {
    await subscription?.cancel();
    closed = true;
  };
  return controller.stream;
}
