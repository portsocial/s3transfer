import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:meta/meta.dart';

const _formatVersion = 1;
const _algorithmAes256Gcm = 1;
const _headerSize = 64;
const _frameHeaderSize = 24;
const _noncePrefixSize = 4;
const _nonceSize = 12;
const _tagSize = 16;
const _keySize = 32;
const _contextSize = 16;
const _maximumChunkSize = 1024 * 1024;
final BigInt _unknownLength = (BigInt.one << 64) - BigInt.one;
final Uint8List _magic = Uint8List.fromList([
  0x53,
  0x33,
  0x54,
  0x4b,
  0x45,
  0x4e,
  0x43,
  0x01,
]);

@immutable
final class EncryptionOptions {
  const EncryptionOptions({
    required this.key,
    required this.contextId,
    this.chunkSize = 64 * 1024,
    this.knownLength,
  });

  final List<int> key;
  final List<int> contextId;
  final int chunkSize;
  final BigInt? knownLength;
}

@immutable
final class EncryptionHeader {
  const EncryptionHeader({
    required this.knownLength,
    required this.plaintextLength,
    required this.chunkSize,
    required this.noncePrefix,
    required this.contextId,
  });

  final bool knownLength;
  final BigInt plaintextLength;
  final int chunkSize;
  final Uint8List noncePrefix;
  final Uint8List contextId;
}

class EncryptionException implements Exception {
  const EncryptionException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

final class EncryptionFormatException extends EncryptionException {
  const EncryptionFormatException(super.message);
}

final class EncryptionTruncatedException extends EncryptionFormatException {
  const EncryptionTruncatedException(super.message);
}

final class EncryptionAuthenticationException extends EncryptionException {
  const EncryptionAuthenticationException(super.message);
}

final class EncryptionContextException extends EncryptionException {
  const EncryptionContextException(super.message);
}

BigInt encryptedSize(BigInt plaintextLength, int chunkSize) {
  _validateChunkSize(chunkSize);
  if (plaintextLength < BigInt.zero || plaintextLength >= _unknownLength) {
    throw ArgumentError.value(
      plaintextLength,
      'plaintextLength',
      'must be a valid uint64 value',
    );
  }
  final size = BigInt.from(chunkSize);
  var frames = plaintextLength ~/ size;
  if (plaintextLength % size != BigInt.zero || frames == BigInt.zero) {
    frames += BigInt.one;
  }
  final total =
      BigInt.from(_headerSize) +
      plaintextLength +
      frames * BigInt.from(_frameHeaderSize + _tagSize);
  final maximum = _unknownLength;
  if (total > maximum) {
    throw ArgumentError('encrypted size exceeds uint64');
  }
  return total;
}

Future<Uint8List> encryptBytes(
  List<int> plaintext,
  EncryptionOptions options,
) async {
  final random = Random.secure();
  final prefix = Uint8List.fromList(
    List<int>.generate(_noncePrefixSize, (_) => random.nextInt(256)),
  );
  return encryptBytesWithPrefixForTesting(plaintext, options, prefix);
}

@visibleForTesting
Future<Uint8List> encryptBytesWithPrefixForTesting(
  List<int> plaintext,
  EncryptionOptions options,
  List<int> prefix,
) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in encryptStream(
    Stream<List<int>>.value(plaintext),
    options,
    noncePrefix: Uint8List.fromList(prefix),
  )) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}

Stream<List<int>> encryptStream(
  Stream<List<int>> source,
  EncryptionOptions options, {
  @visibleForTesting Uint8List? noncePrefix,
}) async* {
  _validateOptions(options);
  final prefix = noncePrefix ?? _randomNoncePrefix();
  if (prefix.length != _noncePrefixSize) {
    throw ArgumentError('nonce prefix must be 4 bytes');
  }

  final key = Uint8List.fromList(options.key);
  final contextId = Uint8List.fromList(options.contextId);
  final header = EncryptionHeader(
    knownLength: options.knownLength != null,
    plaintextLength: options.knownLength ?? _unknownLength,
    chunkSize: options.chunkSize,
    noncePrefix: Uint8List.fromList(prefix),
    contextId: contextId,
  );
  final headerBytes = _serializeHeader(header);
  yield headerBytes;

  final algorithm = AesGcm.with256bits();
  final secretKey = SecretKey(key);
  var index = BigInt.zero;
  await for (final chunk in _chunkPlaintext(
    source,
    options.chunkSize,
    options.knownLength,
  )) {
    if (index >= _unknownLength) {
      throw const EncryptionFormatException('too many encryption frames');
    }
    final frameHeader = _serializeFrameHeader(
      index,
      chunk.bytes.length,
      chunk.finalChunk,
    );
    final aad = Uint8List(headerBytes.length + frameHeader.length)
      ..setRange(0, headerBytes.length, headerBytes)
      ..setRange(
        headerBytes.length,
        headerBytes.length + frameHeader.length,
        frameHeader,
      );
    final secretBox = await algorithm.encrypt(
      chunk.bytes,
      secretKey: secretKey,
      nonce: _nonceFor(prefix, index),
      aad: aad,
    );
    yield frameHeader;
    yield Uint8List.fromList(secretBox.cipherText);
    yield Uint8List.fromList(secretBox.mac.bytes);
    index += BigInt.one;
  }
}

Future<Uint8List> decryptBytes(
  List<int> encrypted, {
  required List<int> key,
  required List<int> expectedContextId,
  required BigInt maxPlaintextBytes,
}) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in decryptStream(
    Stream<List<int>>.value(encrypted),
    key: key,
    expectedContextId: expectedContextId,
    maxPlaintextBytes: maxPlaintextBytes,
  )) {
    builder.add(chunk);
  }
  return builder.takeBytes();
}

Stream<List<int>> decryptStream(
  Stream<List<int>> encrypted, {
  required List<int> key,
  required List<int> expectedContextId,
  required BigInt maxPlaintextBytes,
}) async* {
  if (key.length != _keySize) {
    throw ArgumentError('AES-256-GCM key must be 32 bytes');
  }
  if (expectedContextId.length != _contextSize) {
    throw ArgumentError('encryption context must be 16 bytes');
  }
  if (maxPlaintextBytes <= BigInt.zero) {
    throw ArgumentError('maximum plaintext size must be positive');
  }

  final reader = _ByteStreamReader(encrypted);
  try {
    final headerBytes = await reader.readExact(_headerSize);
    final header = _parseHeader(headerBytes);
    if (!_constantTimeBytesEqual(header.contextId, expectedContextId)) {
      throw const EncryptionContextException(
        'encrypted container context does not match',
      );
    }
    if (header.knownLength && header.plaintextLength > maxPlaintextBytes) {
      throw const EncryptionFormatException(
        'declared plaintext exceeds the configured limit',
      );
    }

    final algorithm = AesGcm.with256bits();
    final secretKey = SecretKey(Uint8List.fromList(key));
    var expectedIndex = BigInt.zero;
    var totalPlaintext = BigInt.zero;
    while (true) {
      final frameHeader = await reader.readExact(_frameHeaderSize);
      final frame = _parseFrameHeader(frameHeader);
      if (frame.index != expectedIndex) {
        throw const EncryptionFormatException(
          'encrypted frame index is out of order',
        );
      }
      if (frame.plaintextLength > header.chunkSize ||
          (!frame.finalFrame && frame.plaintextLength != header.chunkSize)) {
        throw const EncryptionFormatException(
          'encrypted frame length is invalid',
        );
      }
      final nextTotal = totalPlaintext + BigInt.from(frame.plaintextLength);
      if (nextTotal > maxPlaintextBytes) {
        throw const EncryptionFormatException(
          'decrypted plaintext exceeds the configured limit',
        );
      }
      if (header.knownLength) {
        if (nextTotal > header.plaintextLength) {
          throw const EncryptionFormatException(
            'encrypted frame exceeds declared length',
          );
        }
        if (frame.finalFrame != (nextTotal == header.plaintextLength)) {
          throw const EncryptionFormatException(
            'encrypted final frame does not match declared length',
          );
        }
      }

      final sealed = await reader.readExact(frame.ciphertextLength + _tagSize);
      final aad = Uint8List(headerBytes.length + frameHeader.length)
        ..setRange(0, headerBytes.length, headerBytes)
        ..setRange(
          headerBytes.length,
          headerBytes.length + frameHeader.length,
          frameHeader,
        );
      late final List<int> plaintext;
      try {
        plaintext = await algorithm.decrypt(
          SecretBox(
            sealed.sublist(0, frame.ciphertextLength),
            nonce: _nonceFor(header.noncePrefix, frame.index),
            mac: Mac(sealed.sublist(frame.ciphertextLength)),
          ),
          secretKey: secretKey,
          aad: aad,
        );
      } on SecretBoxAuthenticationError {
        throw const EncryptionAuthenticationException(
          'encrypted frame authentication failed',
        );
      } catch (error) {
        if (error.toString().toLowerCase().contains('authentication')) {
          throw const EncryptionAuthenticationException(
            'encrypted frame authentication failed',
          );
        }
        rethrow;
      }
      if (plaintext.length != frame.plaintextLength) {
        throw const EncryptionFormatException(
          'authenticated frame length mismatch',
        );
      }
      yield Uint8List.fromList(plaintext);
      totalPlaintext = nextTotal;

      if (frame.finalFrame) {
        if (await reader.readByte() != null) {
          throw const EncryptionFormatException(
            'trailing bytes after final encrypted frame',
          );
        }
        return;
      }
      if (expectedIndex >= _unknownLength - BigInt.one) {
        throw const EncryptionFormatException('too many encrypted frames');
      }
      expectedIndex += BigInt.one;
    }
  } finally {
    await reader.cancel();
  }
}

Future<EncryptionHeader> inspectHeader(List<int> encrypted) async {
  if (encrypted.length < _headerSize) {
    throw const EncryptionTruncatedException('encrypted header is truncated');
  }
  return _parseHeader(Uint8List.fromList(encrypted.take(_headerSize).toList()));
}

Stream<_PlaintextChunk> _chunkPlaintext(
  Stream<List<int>> source,
  int chunkSize,
  BigInt? knownLength,
) async* {
  final held = <int>[];
  var read = BigInt.zero;
  await for (final input in source) {
    if (input.isEmpty) {
      continue;
    }
    var offset = 0;
    while (offset < input.length) {
      if (held.length == chunkSize) {
        yield _PlaintextChunk(Uint8List.fromList(held), false);
        held.clear();
      }
      final take = min(chunkSize - held.length, input.length - offset);
      held.addAll(input.sublist(offset, offset + take));
      offset += take;
      read += BigInt.from(take);
      if (knownLength != null && read > knownLength) {
        throw const EncryptionFormatException(
          'source exceeds declared plaintext length',
        );
      }
    }
  }
  if (knownLength != null && read != knownLength) {
    throw const EncryptionTruncatedException(
      'source ended before declared plaintext length',
    );
  }
  yield _PlaintextChunk(Uint8List.fromList(held), true);
}

final class _PlaintextChunk {
  const _PlaintextChunk(this.bytes, this.finalChunk);

  final Uint8List bytes;
  final bool finalChunk;
}

Uint8List _serializeHeader(EncryptionHeader header) {
  final bytes = Uint8List(_headerSize);
  bytes.setRange(0, 8, _magic);
  final data = ByteData.sublistView(bytes);
  data.setUint16(8, _formatVersion);
  data.setUint16(10, _algorithmAes256Gcm);
  if (header.knownLength) {
    data.setUint32(12, 1);
  }
  data.setUint32(16, _headerSize);
  data.setUint32(20, header.chunkSize);
  _writeUint64(data, 28, header.plaintextLength);
  bytes.setRange(36, 40, header.noncePrefix);
  bytes.setRange(44, 60, header.contextId);
  return bytes;
}

EncryptionHeader _parseHeader(Uint8List bytes) {
  if (!_constantTimeBytesEqual(bytes.sublist(0, 8), _magic)) {
    throw const EncryptionFormatException(
      'encrypted container magic is invalid',
    );
  }
  final data = ByteData.sublistView(bytes);
  if (data.getUint16(8) != _formatVersion) {
    throw const EncryptionFormatException(
      'encrypted container version is unsupported',
    );
  }
  if (data.getUint16(10) != _algorithmAes256Gcm) {
    throw const EncryptionFormatException(
      'encrypted container algorithm is unsupported',
    );
  }
  final flags = data.getUint32(12);
  if ((flags & ~1) != 0 ||
      data.getUint32(16) != _headerSize ||
      data.getUint32(24) != 0 ||
      data.getUint32(40) != 0 ||
      data.getUint32(60) != 0) {
    throw const EncryptionFormatException(
      'encrypted container header is invalid',
    );
  }
  final chunkSize = data.getUint32(20);
  _validateChunkSize(chunkSize);
  final plaintextLength = _readUint64(data, 28);
  final knownLength = flags == 1;
  if (knownLength && plaintextLength == _unknownLength) {
    throw const EncryptionFormatException(
      'known length uses the unknown sentinel',
    );
  }
  if (!knownLength && plaintextLength != _unknownLength) {
    throw const EncryptionFormatException('unknown length field is invalid');
  }
  return EncryptionHeader(
    knownLength: knownLength,
    plaintextLength: plaintextLength,
    chunkSize: chunkSize,
    noncePrefix: Uint8List.fromList(bytes.sublist(36, 40)),
    contextId: Uint8List.fromList(bytes.sublist(44, 60)),
  );
}

Uint8List _serializeFrameHeader(
  BigInt index,
  int plaintextLength,
  bool finalChunk,
) {
  final bytes = Uint8List(_frameHeaderSize);
  final data = ByteData.sublistView(bytes);
  _writeUint64(data, 0, index);
  data.setUint32(8, plaintextLength);
  data.setUint32(12, plaintextLength);
  if (finalChunk) {
    data.setUint16(16, 1);
  }
  return bytes;
}

_EncryptedFrame _parseFrameHeader(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final flags = data.getUint16(16);
  if ((flags & ~1) != 0 || data.getUint16(18) != 0 || data.getUint32(20) != 0) {
    throw const EncryptionFormatException('encrypted frame header is invalid');
  }
  final plaintextLength = data.getUint32(8);
  final ciphertextLength = data.getUint32(12);
  if (plaintextLength != ciphertextLength) {
    throw const EncryptionFormatException('encrypted frame lengths differ');
  }
  return _EncryptedFrame(
    _readUint64(data, 0),
    plaintextLength,
    ciphertextLength,
    flags == 1,
  );
}

final class _EncryptedFrame {
  const _EncryptedFrame(
    this.index,
    this.plaintextLength,
    this.ciphertextLength,
    this.finalFrame,
  );

  final BigInt index;
  final int plaintextLength;
  final int ciphertextLength;
  final bool finalFrame;
}

Uint8List _nonceFor(List<int> prefix, BigInt index) {
  final nonce = Uint8List(_nonceSize)..setRange(0, _noncePrefixSize, prefix);
  _writeUint64(ByteData.sublistView(nonce), _noncePrefixSize, index);
  return nonce;
}

Uint8List _randomNoncePrefix() {
  final random = Random.secure();
  return Uint8List.fromList(
    List<int>.generate(_noncePrefixSize, (_) => random.nextInt(256)),
  );
}

void _validateOptions(EncryptionOptions options) {
  if (options.key.length != _keySize) {
    throw ArgumentError('AES-256-GCM key must be 32 bytes');
  }
  if (options.contextId.length != _contextSize) {
    throw ArgumentError('encryption context must be 16 bytes');
  }
  _validateChunkSize(options.chunkSize);
  if (options.knownLength != null &&
      (options.knownLength! < BigInt.zero ||
          options.knownLength! >= _unknownLength)) {
    throw ArgumentError('known plaintext length must be a valid uint64');
  }
}

void _validateChunkSize(int chunkSize) {
  if (chunkSize < 1 || chunkSize > _maximumChunkSize) {
    throw ArgumentError('encryption chunk size is outside the supported range');
  }
}

void _writeUint64(ByteData data, int offset, BigInt value) {
  if (value < BigInt.zero || value >= BigInt.one << 64) {
    throw ArgumentError('uint64 value out of range');
  }
  var remaining = value;
  for (var index = 7; index >= 0; index--) {
    data.setUint8(offset + index, (remaining & BigInt.from(0xff)).toInt());
    remaining >>= 8;
  }
}

BigInt _readUint64(ByteData data, int offset) {
  var value = BigInt.zero;
  for (var index = 0; index < 8; index++) {
    value = (value << 8) | BigInt.from(data.getUint8(offset + index));
  }
  return value;
}

bool _constantTimeBytesEqual(List<int> left, List<int> right) {
  if (left.length != right.length) {
    return false;
  }
  var difference = 0;
  for (var index = 0; index < left.length; index++) {
    difference |= left[index] ^ right[index];
  }
  return difference == 0;
}

final class _ByteStreamReader {
  _ByteStreamReader(Stream<List<int>> stream)
    : _iterator = StreamIterator<List<int>>(stream);

  final StreamIterator<List<int>> _iterator;
  List<int>? _current;
  int _offset = 0;

  Future<Uint8List> readExact(int length) async {
    final result = Uint8List(length);
    var written = 0;
    while (written < length) {
      if (_current == null || _offset >= _current!.length) {
        if (!await _iterator.moveNext()) {
          throw const EncryptionTruncatedException(
            'encrypted container ended early',
          );
        }
        _current = _iterator.current;
        _offset = 0;
      }
      final take = min(length - written, _current!.length - _offset);
      result.setRange(
        written,
        written + take,
        _current!.sublist(_offset, _offset + take),
      );
      written += take;
      _offset += take;
    }
    return result;
  }

  Future<int?> readByte() async {
    while (_current == null || _offset >= _current!.length) {
      if (!await _iterator.moveNext()) {
        return null;
      }
      _current = _iterator.current;
      _offset = 0;
    }
    return _current![_offset++];
  }

  Future<void> cancel() => _iterator.cancel();
}
