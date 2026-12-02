package encryption

import (
	"bytes"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"math"
	"os"
	"testing"
)

func TestCanonicalVectors(t *testing.T) {
	t.Parallel()

	data, err := os.ReadFile("../../integration/fixtures/encryption/v1-vectors.json")
	if err != nil {
		t.Fatalf("read canonical vectors: %v", err)
	}
	var vectors []canonicalVector
	if err := json.Unmarshal(data, &vectors); err != nil {
		t.Fatalf("decode canonical vectors: %v", err)
	}

	for _, vector := range vectors {
		vector := vector
		t.Run(vector.Name, func(t *testing.T) {
			t.Parallel()

			key := decodeHex(t, vector.Key)
			noncePrefix := decodeHex(t, vector.NoncePrefix)
			contextID := decodeHex(t, vector.ContextID)
			plaintext := decodeHex(t, vector.Plaintext)
			expected := decodeHex(t, vector.Container)
			options := EncryptOptions{
				Key:       key,
				ContextID: contextID,
				ChunkSize: vector.ChunkSize,
			}
			if vector.KnownLength {
				length := uint64(len(plaintext))
				options.KnownLength = &length
			}

			var encrypted bytes.Buffer
			prefix := [noncePrefixSize]byte{}
			copy(prefix[:], noncePrefix)
			if err := encryptWithPrefix(
				&encrypted,
				bytes.NewReader(plaintext),
				options,
				prefix,
			); err != nil {
				t.Fatalf("encryptWithPrefix(): %v", err)
			}
			if !bytes.Equal(encrypted.Bytes(), expected) {
				t.Fatalf(
					"encrypted container = %x, want %x",
					encrypted.Bytes(),
					expected,
				)
			}
			if vector.KnownLength {
				encryptedSize, err := EncryptedSize(
					uint64(len(plaintext)),
					options.ChunkSize,
				)
				if err != nil {
					t.Fatalf("EncryptedSize(): %v", err)
				}
				if encryptedSize != uint64(len(expected)) {
					t.Fatalf(
						"EncryptedSize() = %d, want %d",
						encryptedSize,
						len(expected),
					)
				}
			}

			var decrypted bytes.Buffer
			err := Decrypt(
				&decrypted,
				bytes.NewReader(expected),
				DecryptOptions{
					Key:          key,
					ContextID:    contextID,
					MaxPlaintext: 1 << 30,
				},
			)
			if err != nil {
				t.Fatalf("Decrypt(): %v", err)
			}
			if !bytes.Equal(decrypted.Bytes(), plaintext) {
				t.Fatalf(
					"decrypted plaintext = %x, want %x",
					decrypted.Bytes(),
					plaintext,
				)
			}
		})
	}
}

func TestDecryptRejectsCorruptionAndTrailingData(t *testing.T) {
	t.Parallel()

	key := sequentialBytes(32)
	contextID := sequentialBytes(16)
	plaintext := []byte("0123456789abcdef")
	encrypted, err := EncryptBytes(
		plaintext,
		key,
		contextID,
		4,
	)
	if err != nil {
		t.Fatalf("EncryptBytes(): %v", err)
	}
	options := DecryptOptions{
		Key:          key,
		ContextID:    contextID,
		MaxPlaintext: 1024,
	}

	tampered := append([]byte{}, encrypted...)
	tampered[len(tampered)-1] ^= 0x01
	if err := Decrypt(io.Discard, bytes.NewReader(tampered), options); !errors.Is(
		err,
		ErrAuthentication,
	) {
		t.Fatalf("tampered error = %v, want ErrAuthentication", err)
	}

	truncated := encrypted[:len(encrypted)-1]
	if err := Decrypt(io.Discard, bytes.NewReader(truncated), options); !errors.Is(
		err,
		ErrTruncated,
	) {
		t.Fatalf("truncated error = %v, want ErrTruncated", err)
	}

	trailing := append(encrypted, 0)
	if err := Decrypt(io.Discard, bytes.NewReader(trailing), options); !errors.Is(
		err,
		ErrMalformed,
	) {
		t.Fatalf("trailing error = %v, want ErrMalformed", err)
	}

	wrongContext := append([]byte{}, contextID...)
	wrongContext[0] ^= 1
	options.ContextID = wrongContext
	if err := Decrypt(io.Discard, bytes.NewReader(encrypted), options); !errors.Is(
		err,
		ErrContext,
	) {
		t.Fatalf("context error = %v, want ErrContext", err)
	}
}

func TestEncryptedSizeRejectsOverflow(t *testing.T) {
	t.Parallel()

	_, err := EncryptedSize(math.MaxUint64-1, maximumChunkSize)
	if !errors.Is(err, ErrLimit) {
		t.Fatalf("EncryptedSize overflow error = %v, want ErrLimit", err)
	}
}

func TestEncryptUsesFreshNoncePrefix(t *testing.T) {
	t.Parallel()

	key := sequentialBytes(32)
	contextID := sequentialBytes(16)
	length := uint64(8)
	options := EncryptOptions{
		Key:         key,
		ContextID:   contextID,
		ChunkSize:   4,
		KnownLength: &length,
	}

	plaintext := []byte("abcdefgh")
	var first bytes.Buffer
	if err := Encrypt(&first, bytes.NewReader(plaintext), options); err != nil {
		t.Fatalf("Encrypt(first): %v", err)
	}
	var second bytes.Buffer
	if err := Encrypt(&second, bytes.NewReader(plaintext), options); err != nil {
		t.Fatalf("Encrypt(second): %v", err)
	}
	if bytes.Equal(first.Bytes(), second.Bytes()) {
		t.Fatal("separate encryptions reused the same nonce prefix")
	}
}

func TestDecryptPropagatesReaderFailure(t *testing.T) {
	t.Parallel()

	sentinel := errors.New("reader failed")
	err := Decrypt(
		io.Discard,
		&failingReader{err: sentinel},
		DecryptOptions{
			Key:          sequentialBytes(32),
			ContextID:    sequentialBytes(16),
			MaxPlaintext: 1024,
		},
	)
	if !errors.Is(err, sentinel) {
		t.Fatalf("Decrypt reader error = %v, want %v", err, sentinel)
	}

}

func TestEncryptPropagatesUnexpectedSourceEOF(t *testing.T) {
	t.Parallel()

	length := uint64(8)
	err := Encrypt(
		io.Discard,
		&unexpectedEOFReader{},
		EncryptOptions{
			Key:         sequentialBytes(32),
			ContextID:   sequentialBytes(16),
			ChunkSize:   4,
			KnownLength: &length,
		},
	)
	if !errors.Is(err, io.ErrUnexpectedEOF) {
		t.Fatalf("Encrypt source error = %v, want ErrUnexpectedEOF", err)
	}
}

func TestEncryptAcceptsFinalBytesReturnedWithEOF(t *testing.T) {
	t.Parallel()

	length := uint64(4)
	var encrypted bytes.Buffer
	err := Encrypt(
		&encrypted,
		&dataWithEOFReader{data: []byte("data")},
		EncryptOptions{
			Key:         sequentialBytes(32),
			ContextID:   sequentialBytes(16),
			ChunkSize:   4,
			KnownLength: &length,
		},
	)
	if err != nil {
		t.Fatalf("Encrypt(data+EOF): %v", err)
	}
	plaintext, err := DecryptBytes(
		encrypted.Bytes(),
		sequentialBytes(32),
		sequentialBytes(16),
		4,
	)
	if err != nil {
		t.Fatalf("DecryptBytes(): %v", err)
	}
	if string(plaintext) != "data" {
		t.Fatalf("plaintext = %q", plaintext)
	}
}

func TestCheckedPlaintextAddRejectsOverflow(t *testing.T) {
	t.Parallel()

	_, err := checkedPlaintextAdd(math.MaxUint64-1, 2)
	if !errors.Is(err, ErrLimit) {
		t.Fatalf("checkedPlaintextAdd error = %v, want ErrLimit", err)
	}
}

func TestDecryptPreservesUnexpectedEOF(t *testing.T) {
	t.Parallel()

	err := Decrypt(
		io.Discard,
		&failingReader{err: io.ErrUnexpectedEOF},
		DecryptOptions{
			Key:          sequentialBytes(32),
			ContextID:    sequentialBytes(16),
			MaxPlaintext: 1024,
		},
	)
	if !errors.Is(err, ErrTruncated) || !errors.Is(err, io.ErrUnexpectedEOF) {
		t.Fatalf("Decrypt reader error = %v", err)
	}
}

func TestEncryptRejectsInvalidOptions(t *testing.T) {
	t.Parallel()

	invalidCases := []EncryptOptions{
		{
			Key:       make([]byte, 31),
			ContextID: make([]byte, 16),
			ChunkSize: 4,
		},
		{
			Key:       make([]byte, 32),
			ContextID: make([]byte, 15),
			ChunkSize: 4,
		},
		{
			Key:       make([]byte, 32),
			ContextID: make([]byte, 16),
			ChunkSize: 0,
		},
		{
			Key:       make([]byte, 32),
			ContextID: make([]byte, 16),
			ChunkSize: maximumChunkSize + 1,
		},
	}
	knownSentinel := uint64(unknownLength)
	invalidCases = append(invalidCases, EncryptOptions{
		Key:         make([]byte, 32),
		ContextID:   make([]byte, 16),
		ChunkSize:   4,
		KnownLength: &knownSentinel,
	})

	for index, options := range invalidCases {
		if err := Encrypt(
			io.Discard,
			bytes.NewReader(nil),
			options,
		); err == nil {
			t.Errorf("Encrypt invalid case %d returned nil", index)
		}
	}
}

func TestInspectAndUnknownLengthFinalization(t *testing.T) {
	t.Parallel()

	key := sequentialBytes(32)
	contextID := sequentialBytes(16)
	prefix := [noncePrefixSize]byte{1, 2, 3, 4}
	options := EncryptOptions{
		Key:       key,
		ContextID: contextID,
		ChunkSize: 4,
	}
	var encrypted bytes.Buffer
	if err := encryptWithPrefix(
		&encrypted,
		bytes.NewReader([]byte("abcd")),
		options,
		prefix,
	); err != nil {
		t.Fatalf("encryptWithPrefix(): %v", err)
	}

	header, err := Inspect(bytes.NewReader(encrypted.Bytes()))
	if err != nil {
		t.Fatalf("Inspect(): %v", err)
	}
	if header.KnownLength || header.PlaintextLength != unknownLength {
		t.Fatalf("header = %+v, want unknown length", header)
	}
	if header.ChunkSize != 4 {
		t.Fatalf("chunk size = %d, want 4", header.ChunkSize)
	}
}

type canonicalVector struct {
	Name           string `json:"name"`
	Key            string `json:"key"`
	NoncePrefix    string `json:"nonce_prefix"`
	ContextID      string `json:"context_id"`
	Plaintext      string `json:"plaintext"`
	KnownLength    bool   `json:"known_length"`
	ChunkSize      int    `json:"chunk_size"`
	Container      string `json:"container"`
	ContainerBytes int    `json:"bytes"`
}

type failingReader struct {
	err error
}

func (reader *failingReader) Read([]byte) (int, error) {
	return 0, reader.err
}

type unexpectedEOFReader struct{}

func (reader *unexpectedEOFReader) Read(buffer []byte) (int, error) {
	copy(buffer, "data")
	return 4, io.ErrUnexpectedEOF
}

type dataWithEOFReader struct {
	data []byte
}

func (reader *dataWithEOFReader) Read(buffer []byte) (int, error) {
	count := copy(buffer, reader.data)
	reader.data = reader.data[count:]
	return count, io.EOF
}

func decodeHex(t *testing.T, value string) []byte {
	t.Helper()
	decoded, err := hex.DecodeString(value)
	if err != nil {
		t.Fatalf("decode hex: %v", err)
	}
	return decoded
}

func sequentialBytes(size int) []byte {
	value := make([]byte, size)
	for index := range value {
		value[index] = byte(index)
	}
	return value
}
