import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:s3_transfer/src/encryption.dart';
import 'package:s3_transfer/s3_transfer.dart' hide EncryptionOptions;
import 'package:s3_transfer/src/encrypted_source.dart';
import 'package:test/test.dart';

void main() {
  test('reproduces all canonical Go/Node encryption vectors', () async {
    final decoded = jsonDecode(
      File('../../integration/fixtures/encryption/v1-vectors.json')
          .readAsStringSync(),
    ) as List<dynamic>;

    for (final json in decoded.cast<Map<String, dynamic>>()) {
      final key = _hex(json['key'] as String);
      final prefix = _hex(json['nonce_prefix'] as String);
      final context = _hex(json['context_id'] as String);
      final plaintext = _hex(json['plaintext'] as String);
      final expected = _hex(json['container'] as String);
      final knownLength = json['known_length'] as bool
          ? BigInt.from(plaintext.length)
          : null;
      final options = EncryptionOptions(
        key: key,
        contextId: context,
        chunkSize: json['chunk_size'] as int,
        knownLength: knownLength,
      );

      final encrypted = await encryptBytesWithPrefixForTesting(
        plaintext,
        options,
        prefix,
      );
      expect(encrypted, expected, reason: json['name'] as String);

      final decrypted = await decryptBytes(
        encrypted,
        key: key,
        expectedContextId: context,
        maxPlaintextBytes: BigInt.from(1024),
      );
      expect(decrypted, plaintext, reason: json['name'] as String);

      if (knownLength != null) {
        expect(
          encryptedSize(knownLength, options.chunkSize),
          BigInt.from(expected.length),
        );
      }
    }
  });

  test(
    'decrypt rejects tampering, truncation, trailing, and wrong context',
    () async {
      final key = Uint8List.fromList(List<int>.generate(32, (index) => index));
      final context = Uint8List.fromList(
        List<int>.generate(16, (index) => index),
      );
      final encrypted = await encryptBytes(
        Uint8List.fromList(List<int>.generate(10, (index) => index)),
        EncryptionOptions(
          key: key,
          contextId: context,
          chunkSize: 4,
          knownLength: BigInt.from(10),
        ),
      );

      final tampered = Uint8List.fromList(encrypted);
      tampered[tampered.length - 1] ^= 1;
      await expectLater(
        decryptBytes(
          tampered,
          key: key,
          expectedContextId: context,
          maxPlaintextBytes: BigInt.from(100),
        ),
        throwsA(isA<EncryptionAuthenticationException>()),
      );
      await expectLater(
        decryptBytes(
          encrypted.sublist(0, encrypted.length - 1),
          key: key,
          expectedContextId: context,
          maxPlaintextBytes: BigInt.from(100),
        ),
        throwsA(isA<EncryptionTruncatedException>()),
      );
      await expectLater(
        decryptBytes(
          Uint8List.fromList([...encrypted, 0]),
          key: key,
          expectedContextId: context,
          maxPlaintextBytes: BigInt.from(100),
        ),
        throwsA(isA<EncryptionFormatException>()),
      );
      await expectLater(
        decryptBytes(
          encrypted,
          key: key,
          expectedContextId: Uint8List(16),
          maxPlaintextBytes: BigInt.from(100),
        ),
        throwsA(isA<EncryptionContextException>()),
      );
    },
  );

  test('encrypted size rejects uint64 overflow', () {
    expect(
      () => encryptedSize(BigInt.parse('18446744073709551615'), 1024),
      throwsArgumentError,
    );
  });

  test('encrypted source replays exact full and ranged ciphertext', () async {
    final plaintext = Uint8List.fromList(
      List<int>.generate(128, (index) => index),
    );
    final source = await EncryptedTransferSource.stage(
      TransferSource.bytes(plaintext),
      EncryptionOptions(
        key: sequentialBytes(32),
        contextId: sequentialBytes(16),
        chunkSize: 17,
        knownLength: BigInt.from(plaintext.length),
      ),
      maximumBytes: 1024,
    );

    final full = await _streamBytes(source.open());
    final ranged = await _streamBytes(source.open(start: 11, length: 37));
    expect(ranged, full.sublist(11, 48));
    expect(source.length, full.length);
  });
}

Future<Uint8List> _streamBytes(Stream<List<int>> source) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in source) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}

Uint8List _hex(String value) {
  return Uint8List.fromList([
    for (var offset = 0; offset < value.length; offset += 2)
      int.parse(value.substring(offset, offset + 2), radix: 16),
  ]);
}

Uint8List sequentialBytes(int length) {
  return Uint8List.fromList(List<int>.generate(length, (index) => index));
}
