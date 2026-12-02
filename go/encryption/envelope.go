package encryption

import (
	"bufio"
	"bytes"
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/subtle"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"math"
)

const (
	formatVersion       = 1
	algorithmAES256GCM  = 1
	headerSize          = 64
	frameHeaderSize     = 24
	noncePrefixSize     = 4
	nonceSize           = 12
	authenticationTag   = 16
	keySize             = 32
	contextIDSize       = 16
	maximumChunkSize    = 1024 * 1024
	knownLengthFlag     = 1
	finalFrameFlag      = 1
	unknownLength       = uint64(math.MaxUint64)
	maximumFrameIndex   = unknownLength - 1
	encryptedSizeBase   = headerSize
	encryptedFrameExtra = frameHeaderSize + authenticationTag
)

var (
	magic = [8]byte{'S', '3', 'T', 'K', 'E', 'N', 'C', 1}

	// ErrMalformed reports strict binary-framing or length errors.
	ErrMalformed = errors.New("malformed encrypted container")
	// ErrTruncated reports incomplete input before final authenticated framing.
	ErrTruncated = errors.New("truncated encrypted container")
	// ErrAuthentication reports authenticated-decryption failure.
	ErrAuthentication = errors.New("encrypted container authentication failed")
	// ErrContext reports a context ID mismatch.
	ErrContext = errors.New("encrypted container context mismatch")
	// ErrLimit reports a configured or format size limit.
	ErrLimit = errors.New("encrypted container size limit exceeded")
	// ErrUnsupported reports an unsupported format or algorithm.
	ErrUnsupported = errors.New("encrypted container format is unsupported")
)

// EncryptOptions configures one interoperable encrypted stream.
type EncryptOptions struct {
	Key         []byte
	ContextID   []byte
	ChunkSize   int
	KnownLength *uint64
}

// DecryptOptions configures strict decryption.
type DecryptOptions struct {
	Key          []byte
	ContextID    []byte
	MaxPlaintext uint64
}

// Header is parsed, validated encrypted-container metadata.
type Header struct {
	KnownLength     bool
	PlaintextLength uint64
	ChunkSize       int
	NoncePrefix     [noncePrefixSize]byte
	ContextID       [contextIDSize]byte
}

// Encrypt encrypts a stream using a fresh cryptographic nonce prefix.
func Encrypt(
	destination io.Writer,
	source io.Reader,
	options EncryptOptions,
) error {
	if err := validateEncryptOptions(options); err != nil {
		return err
	}
	var prefix [noncePrefixSize]byte
	if _, err := io.ReadFull(rand.Reader, prefix[:]); err != nil {
		return fmt.Errorf("generate encryption nonce prefix: %w", err)
	}
	return encryptWithPrefix(destination, source, options, prefix)
}

// EncryptBytes encrypts an in-memory value with a known length.
func EncryptBytes(
	plaintext []byte,
	key []byte,
	contextID []byte,
	chunkSize int,
) ([]byte, error) {
	length := uint64(len(plaintext))
	var encrypted bytes.Buffer
	err := Encrypt(
		&encrypted,
		bytes.NewReader(plaintext),
		EncryptOptions{
			Key:         key,
			ContextID:   contextID,
			ChunkSize:   chunkSize,
			KnownLength: &length,
		},
	)
	if err != nil {
		return nil, err
	}
	return encrypted.Bytes(), nil
}

// Decrypt authenticates and decrypts a complete encrypted stream.
func Decrypt(
	destination io.Writer,
	source io.Reader,
	options DecryptOptions,
) error {
	gcm, err := newGCM(options.Key)
	if err != nil {
		return err
	}
	if len(options.ContextID) != contextIDSize {
		return fmt.Errorf("%w: context ID must be 16 bytes", ErrContext)
	}
	if options.MaxPlaintext == 0 || options.MaxPlaintext == unknownLength {
		return fmt.Errorf("%w: maximum plaintext size is required", ErrLimit)
	}

	reader := bufio.NewReader(source)
	headerBytes := make([]byte, headerSize)
	header, err := readHeader(reader, headerBytes)
	if err != nil {
		return err
	}
	if subtle.ConstantTimeCompare(header.ContextID[:], options.ContextID) != 1 {
		return ErrContext
	}
	if header.KnownLength && header.PlaintextLength > options.MaxPlaintext {
		return fmt.Errorf("%w: declared plaintext exceeds the configured limit", ErrLimit)
	}

	var expectedIndex uint64
	var totalPlaintext uint64
	for {
		frameHeader := make([]byte, frameHeaderSize)
		if _, err := io.ReadFull(reader, frameHeader); err != nil {
			return readError("frame header", err)
		}
		frame, err := parseFrameHeader(frameHeader)
		if err != nil {
			return err
		}
		if frame.index != expectedIndex {
			return fmt.Errorf("%w: unexpected frame index", ErrMalformed)
		}
		if frame.plaintextLength > uint32(header.ChunkSize) {
			return fmt.Errorf("%w: frame exceeds chunk size", ErrMalformed)
		}
		if !frame.final && frame.plaintextLength != uint32(header.ChunkSize) {
			return fmt.Errorf("%w: non-final frame is not full", ErrMalformed)
		}

		nextTotal := totalPlaintext + uint64(frame.plaintextLength)
		if nextTotal < totalPlaintext {
			return fmt.Errorf("%w: plaintext length overflow", ErrLimit)
		}
		if nextTotal > options.MaxPlaintext {
			return fmt.Errorf("%w: decrypted plaintext exceeds the configured limit", ErrLimit)
		}
		if header.KnownLength {
			if nextTotal > header.PlaintextLength {
				return fmt.Errorf("%w: frame exceeds declared length", ErrMalformed)
			}
			mustBeFinal := nextTotal == header.PlaintextLength
			if frame.final != mustBeFinal {
				return fmt.Errorf("%w: invalid final frame for declared length", ErrMalformed)
			}
		}

		sealed := make([]byte, int(frame.ciphertextLength)+authenticationTag)
		if _, err = io.ReadFull(reader, sealed); err != nil {
			return readError("frame body", err)
		}
		associatedData := make([]byte, 0, headerSize+frameHeaderSize)
		associatedData = append(associatedData, headerBytes...)
		associatedData = append(associatedData, frameHeader...)
		nonce := nonceFor(header.NoncePrefix, frame.index)
		plaintext, err := gcm.Open(
			nil,
			nonce[:],
			sealed,
			associatedData,
		)
		if err != nil {
			return ErrAuthentication
		}
		clear(sealed)
		if len(plaintext) != int(frame.plaintextLength) {
			clear(plaintext)
			return fmt.Errorf("%w: authenticated length mismatch", ErrMalformed)
		}
		if err := writeAll(destination, plaintext); err != nil {
			clear(plaintext)
			return fmt.Errorf("write decrypted plaintext: %w", err)
		}
		clear(plaintext)
		totalPlaintext = nextTotal

		if frame.final {
			if _, err := reader.ReadByte(); err == nil {
				return fmt.Errorf("%w: trailing bytes after final frame", ErrMalformed)
			} else if !errors.Is(err, io.EOF) {
				return fmt.Errorf("read after final frame: %w", err)
			}
			return nil
		}
		if expectedIndex >= maximumFrameIndex {
			return fmt.Errorf("%w: too many encrypted frames", ErrLimit)
		}
		expectedIndex++
	}
}

// DecryptBytes decrypts a complete in-memory container.
func DecryptBytes(
	encrypted []byte,
	key []byte,
	contextID []byte,
	maxPlaintext uint64,
) ([]byte, error) {
	var plaintext bytes.Buffer
	err := Decrypt(
		&plaintext,
		bytes.NewReader(encrypted),
		DecryptOptions{
			Key:          key,
			ContextID:    contextID,
			MaxPlaintext: maxPlaintext,
		},
	)
	if err != nil {
		return nil, err
	}
	return plaintext.Bytes(), nil
}

// Inspect parses and validates the fixed container header.
func Inspect(source io.Reader) (Header, error) {
	var headerBytes [headerSize]byte
	return readHeader(source, headerBytes[:])
}

// EncryptedSize returns the exact V1 container size for a known-length stream.
func EncryptedSize(plaintextLength uint64, chunkSize int) (uint64, error) {
	if err := validateChunkSize(chunkSize); err != nil {
		return 0, err
	}
	if plaintextLength == unknownLength {
		return 0, fmt.Errorf("%w: plaintext length uses the unknown sentinel", ErrLimit)
	}

	frameCount := plaintextLength / uint64(chunkSize)
	if plaintextLength%uint64(chunkSize) != 0 || frameCount == 0 {
		frameCount++
	}
	if plaintextLength > math.MaxUint64-encryptedSizeBase {
		return 0, fmt.Errorf("%w: encrypted size overflows uint64", ErrLimit)
	}
	baseSize := encryptedSizeBase + plaintextLength
	maxOverhead := math.MaxUint64 - baseSize
	if frameCount > maxOverhead/encryptedFrameExtra {
		return 0, fmt.Errorf("%w: encrypted size overflows uint64", ErrLimit)
	}
	return baseSize + frameCount*encryptedFrameExtra, nil
}

func encryptWithPrefix(
	destination io.Writer,
	source io.Reader,
	options EncryptOptions,
	prefix [noncePrefixSize]byte,
) error {
	if err := validateEncryptOptions(options); err != nil {
		return err
	}
	gcm, err := newGCM(options.Key)
	if err != nil {
		return err
	}

	header := Header{
		ChunkSize:       options.ChunkSize,
		NoncePrefix:     prefix,
		PlaintextLength: unknownLength,
	}
	copy(header.ContextID[:], options.ContextID)
	if options.KnownLength != nil {
		header.KnownLength = true
		header.PlaintextLength = *options.KnownLength
	}
	headerBytes := serializeHeader(header)
	if err := writeAll(destination, headerBytes); err != nil {
		return fmt.Errorf("write encrypted header: %w", err)
	}

	reader := bufio.NewReader(source)
	chunk := make([]byte, options.ChunkSize)
	defer clear(chunk)
	var index uint64
	var written uint64
	for {
		plaintext, final, err := readEncryptionChunk(
			reader,
			chunk,
			options.KnownLength,
			written,
		)
		if err != nil {
			return err
		}
		if options.KnownLength != nil && written > *options.KnownLength {
			return fmt.Errorf("%w: source length overflow", ErrLimit)
		}
		frameHeader := serializeFrameHeader(
			index,
			uint32(len(plaintext)),
			final,
		)
		associatedData := make([]byte, 0, headerSize+frameHeaderSize)
		associatedData = append(associatedData, headerBytes...)
		associatedData = append(associatedData, frameHeader...)
		nonce := nonceFor(prefix, index)
		sealed := gcm.Seal(nil, nonce[:], plaintext, associatedData)
		clear(plaintext)
		if err := writeAll(destination, frameHeader); err != nil {
			clear(sealed)
			return fmt.Errorf("write encrypted frame header: %w", err)
		}
		if err := writeAll(destination, sealed); err != nil {
			clear(sealed)
			return fmt.Errorf("write encrypted frame body: %w", err)
		}
		clear(sealed)
		nextWritten, err := checkedPlaintextAdd(written, uint64(len(plaintext)))
		if err != nil {
			return err
		}
		written = nextWritten
		if final {
			return nil
		}
		if index >= maximumFrameIndex {
			return fmt.Errorf("%w: too many encryption frames", ErrLimit)
		}
		index++
	}
}

func readEncryptionChunk(
	source *bufio.Reader,
	chunk []byte,
	knownLength *uint64,
	written uint64,
) ([]byte, bool, error) {
	if knownLength != nil {
		remaining := *knownLength - written
		target := len(chunk)
		if uint64(target) > remaining {
			target = int(remaining)
		}
		data := chunk[:target]
		count, reachedEOF, err := readAtMost(source, data)
		if err != nil {
			return nil, false, fmt.Errorf("read known-length source: %w", err)
		}
		earlyEOF := count != target || (reachedEOF && uint64(target) != remaining)
		if earlyEOF {
			return nil, false, fmt.Errorf(
				"%w: known-length source ended early",
				ErrTruncated,
			)
		}
		final := uint64(target) == remaining
		if final && !reachedEOF {
			if _, err := source.ReadByte(); err == nil {
				return nil, false, fmt.Errorf(
					"%w: source exceeds declared length",
					ErrMalformed,
				)
			} else if !errors.Is(err, io.EOF) {
				return nil, false, fmt.Errorf("read known-length source: %w", err)
			}
		}
		return data, final, nil
	}

	count, reachedEOF, err := readAtMost(source, chunk)
	if err != nil {
		return nil, false, fmt.Errorf("read unknown-length source: %w", err)
	}
	if reachedEOF {
		return chunk[:count], true, nil
	}
	if count == len(chunk) {
		_, peekErr := source.Peek(1)
		switch {
		case peekErr == nil:
			return chunk[:count], false, nil
		case errors.Is(peekErr, io.EOF):
			return chunk[:count], true, nil
		default:
			return nil, false, fmt.Errorf("peek unknown-length source: %w", peekErr)
		}
	}
	return nil, false, io.ErrNoProgress
}

func readHeader(source io.Reader, destination []byte) (Header, error) {
	if len(destination) != headerSize {
		return Header{}, fmt.Errorf("%w: header buffer size", ErrMalformed)
	}
	if _, err := io.ReadFull(source, destination); err != nil {
		return Header{}, readError("header", err)
	}
	if !bytes.Equal(destination[0:8], magic[:]) {
		return Header{}, fmt.Errorf("%w: magic", ErrMalformed)
	}
	if binary.BigEndian.Uint16(destination[8:10]) != formatVersion {
		return Header{}, ErrUnsupported
	}
	if binary.BigEndian.Uint16(destination[10:12]) != algorithmAES256GCM {
		return Header{}, ErrUnsupported
	}
	flags := binary.BigEndian.Uint32(destination[12:16])
	if flags&^uint32(knownLengthFlag) != 0 {
		return Header{}, fmt.Errorf("%w: header flags", ErrMalformed)
	}
	if binary.BigEndian.Uint32(destination[16:20]) != headerSize {
		return Header{}, fmt.Errorf("%w: header length", ErrMalformed)
	}
	if binary.BigEndian.Uint32(destination[24:28]) != 0 ||
		binary.BigEndian.Uint32(destination[40:44]) != 0 ||
		binary.BigEndian.Uint32(destination[60:64]) != 0 {
		return Header{}, fmt.Errorf("%w: reserved header bytes", ErrMalformed)
	}
	chunkSize := binary.BigEndian.Uint32(destination[20:24])
	if err := validateChunkSize(int(chunkSize)); err != nil {
		return Header{}, err
	}
	plaintextLength := binary.BigEndian.Uint64(destination[28:36])
	known := flags&knownLengthFlag != 0
	if known && plaintextLength == unknownLength {
		return Header{}, fmt.Errorf("%w: known length uses unknown sentinel", ErrMalformed)
	}
	if !known && plaintextLength != unknownLength {
		return Header{}, fmt.Errorf("%w: unknown length field is not the sentinel", ErrMalformed)
	}

	header := Header{
		KnownLength:     known,
		PlaintextLength: plaintextLength,
		ChunkSize:       int(chunkSize),
	}
	copy(header.NoncePrefix[:], destination[36:40])
	copy(header.ContextID[:], destination[44:60])
	return header, nil
}

type encryptedFrame struct {
	index            uint64
	plaintextLength  uint32
	ciphertextLength uint32
	final            bool
}

func parseFrameHeader(data []byte) (encryptedFrame, error) {
	if len(data) != frameHeaderSize {
		return encryptedFrame{}, fmt.Errorf("%w: frame header size", ErrMalformed)
	}
	flags := binary.BigEndian.Uint16(data[16:18])
	if flags&^uint16(finalFrameFlag) != 0 {
		return encryptedFrame{}, fmt.Errorf("%w: frame flags", ErrMalformed)
	}
	if binary.BigEndian.Uint16(data[18:20]) != 0 ||
		binary.BigEndian.Uint32(data[20:24]) != 0 {
		return encryptedFrame{}, fmt.Errorf("%w: reserved frame bytes", ErrMalformed)
	}
	plaintextLength := binary.BigEndian.Uint32(data[8:12])
	ciphertextLength := binary.BigEndian.Uint32(data[12:16])
	if plaintextLength != ciphertextLength {
		return encryptedFrame{}, fmt.Errorf("%w: ciphertext length", ErrMalformed)
	}
	return encryptedFrame{
		index:            binary.BigEndian.Uint64(data[0:8]),
		plaintextLength:  plaintextLength,
		ciphertextLength: ciphertextLength,
		final:            flags&finalFrameFlag != 0,
	}, nil
}

func serializeHeader(header Header) []byte {
	data := make([]byte, headerSize)
	copy(data[0:8], magic[:])
	binary.BigEndian.PutUint16(data[8:10], formatVersion)
	binary.BigEndian.PutUint16(data[10:12], algorithmAES256GCM)
	if header.KnownLength {
		binary.BigEndian.PutUint32(data[12:16], knownLengthFlag)
	}
	binary.BigEndian.PutUint32(data[16:20], headerSize)
	binary.BigEndian.PutUint32(data[20:24], uint32(header.ChunkSize))
	binary.BigEndian.PutUint64(data[28:36], header.PlaintextLength)
	copy(data[36:40], header.NoncePrefix[:])
	copy(data[44:60], header.ContextID[:])
	return data
}

func serializeFrameHeader(
	index uint64,
	plaintextLength uint32,
	final bool,
) []byte {
	data := make([]byte, frameHeaderSize)
	binary.BigEndian.PutUint64(data[0:8], index)
	binary.BigEndian.PutUint32(data[8:12], plaintextLength)
	binary.BigEndian.PutUint32(data[12:16], plaintextLength)
	if final {
		binary.BigEndian.PutUint16(data[16:18], finalFrameFlag)
	}
	return data
}

func nonceFor(prefix [noncePrefixSize]byte, index uint64) [nonceSize]byte {
	var nonce [nonceSize]byte
	copy(nonce[:noncePrefixSize], prefix[:])
	binary.BigEndian.PutUint64(nonce[noncePrefixSize:], index)
	return nonce
}

func validateEncryptOptions(options EncryptOptions) error {
	if len(options.Key) != keySize {
		return fmt.Errorf("%w: key must be 32 bytes", ErrMalformed)
	}
	if len(options.ContextID) != contextIDSize {
		return fmt.Errorf("%w: context ID must be 16 bytes", ErrMalformed)
	}
	if err := validateChunkSize(options.ChunkSize); err != nil {
		return err
	}
	if options.KnownLength != nil && *options.KnownLength == unknownLength {
		return fmt.Errorf("%w: known length uses unknown sentinel", ErrLimit)
	}
	return nil
}

func validateChunkSize(chunkSize int) error {
	if chunkSize <= 0 || chunkSize > maximumChunkSize {
		return fmt.Errorf("%w: chunk size", ErrLimit)
	}
	return nil
}

func newGCM(key []byte) (cipher.AEAD, error) {
	if len(key) != keySize {
		return nil, fmt.Errorf("%w: key must be 32 bytes", ErrMalformed)
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, fmt.Errorf("create AES cipher: %w", err)
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return nil, fmt.Errorf("create AES-GCM: %w", err)
	}
	return gcm, nil
}

func writeAll(destination io.Writer, data []byte) error {
	for len(data) > 0 {
		count, err := destination.Write(data)
		if err != nil {
			return err
		}
		if count == 0 {
			return io.ErrShortWrite
		}
		data = data[count:]
	}
	return nil
}

func readError(field string, err error) error {
	if errors.Is(err, io.EOF) {
		return fmt.Errorf("%w: %s", ErrTruncated, field)
	}
	if errors.Is(err, io.ErrUnexpectedEOF) {
		return fmt.Errorf("%w: %s: %w", ErrTruncated, field, err)
	}
	return fmt.Errorf("read %s: %w", field, err)
}

func checkedPlaintextAdd(current, addition uint64) (uint64, error) {
	if current > math.MaxUint64-addition {
		return 0, fmt.Errorf("%w: plaintext length overflow", ErrLimit)
	}
	return current + addition, nil
}

func readAtMost(source io.Reader, destination []byte) (int, bool, error) {
	total := 0
	emptyReads := 0
	for total < len(destination) {
		count, err := source.Read(destination[total:])
		if count > 0 {
			total += count
			emptyReads = 0
		} else if err == nil {
			emptyReads++
			if emptyReads >= 100 {
				return total, false, io.ErrNoProgress
			}
		}
		switch {
		case err == nil:
		case errors.Is(err, io.EOF):
			return total, true, nil
		default:
			return total, false, err
		}
	}
	return total, false, nil
}
