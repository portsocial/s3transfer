import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:s3_transfer_flutter/s3_transfer_flutter.dart';

void main() {
  test('XFile source replays bounded ranges', () async {
    final directory = await Directory.systemTemp.createTemp(
      's3-transfer-source-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/input.bin');
    await file.writeAsBytes([1, 2, 3, 4, 5]);
    final source = await XFileTransferSource.create(XFile(file.path));

    final bytes = await source
        .open(start: 1, length: 3)
        .expand((chunk) => chunk)
        .toList();
    final replay = await source
        .open(start: 1, length: 3)
        .expand((chunk) => chunk)
        .toList();

    expect(source.length, 5);
    expect(source.isReplayable, isTrue);
    expect(bytes, [2, 3, 4]);
    expect(replay, bytes);
  });

  test('file destination atomically commits only complete downloads', () async {
    final directory = await Directory.systemTemp.createTemp(
      's3-transfer-destination-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final destinationPath = '${directory.path}/download.bin';
    final destination = FileTransferDestination(destinationPath);
    final sink = await destination.open();

    await sink.add([1, 2]);
    await sink.abort();
    expect(File(destinationPath).existsSync(), isFalse);

    final retrySink = await destination.open();
    await retrySink.add([3, 4, 5]);
    await retrySink.commit();
    expect(await File(destinationPath).readAsBytes(), [3, 4, 5]);
    expect(
      directory.listSync(),
      contains(
        isA<File>().having((file) => file.path, 'path', destinationPath),
      ),
    );
  });
}
