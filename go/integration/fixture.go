package integration

import (
	"fmt"
	"io"
)

// Fixture describes a deterministic stream used across integration runtimes.
type Fixture struct {
	Name   string `json:"name"`
	Size   int64  `json:"size"`
	SHA256 string `json:"sha256"`
}

var fixtureSpecs = []Fixture{
	{
		Name:   "empty",
		Size:   0,
		SHA256: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
	},
	{
		Name:   "one-byte",
		Size:   1,
		SHA256: "4a64a107f0cb32536e5bce6c98c393db21cca7f4ea187ba8c4dca8b51d4ea80a",
	},
	{
		Name:   "50-kib",
		Size:   50 * 1024,
		SHA256: "0db85de6463a60cd5444e05ab95458d0e13744a303756a08b4d3db06db3eeea9",
	},
	{
		Name:   "5-mib",
		Size:   5 * 1024 * 1024,
		SHA256: "7a08184abed2d0db04944fbd5acc5652f5f52e604c02d525edb74a955bb0731b",
	},
	{
		Name:   "5-mib-plus-one",
		Size:   5*1024*1024 + 1,
		SHA256: "b89a1592dc5f653d45a3d7354b32786d765b711edbcbf2f1a320a1f06486fcd0",
	},
	{
		Name:   "32-mib",
		Size:   32 * 1024 * 1024,
		SHA256: "75f70fb5828f5ef1f98f142224ad27620b88f9fb684c720c1bc47162084d3663",
	},
}

// Fixtures returns a copy of the canonical fixture manifest.
func Fixtures() ([]Fixture, error) {
	fixtures := make([]Fixture, len(fixtureSpecs))
	copy(fixtures, fixtureSpecs)
	for _, fixture := range fixtures {
		if fixture.Name == "" {
			return nil, fmt.Errorf("fixture name is empty")
		}
		if fixture.Size < 0 {
			return nil, fmt.Errorf("fixture %q has negative size", fixture.Name)
		}
		if len(fixture.SHA256) != sha256HexLength {
			return nil, fmt.Errorf("fixture %q has invalid sha256", fixture.Name)
		}
	}
	return fixtures, nil
}

// FixtureByName looks up one canonical fixture.
func FixtureByName(name string) (Fixture, error) {
	fixtures, err := Fixtures()
	if err != nil {
		return Fixture{}, err
	}
	for _, fixture := range fixtures {
		if fixture.Name == name {
			return fixture, nil
		}
	}
	return Fixture{}, fmt.Errorf("unknown fixture %q", name)
}

// Open creates a deterministic reader for the fixture bytes.
func (fixture Fixture) Open() (io.Reader, error) {
	return NewPatternReader(fixture.Size)
}

const sha256HexLength = 64

// PatternReader streams the canonical byte function:
//
//	byteAt(offset) = (offset*31 + 17) mod 256
type PatternReader struct {
	remaining int64
	offset    int64
}

// NewPatternReader creates a bounded deterministic stream.
func NewPatternReader(size int64) (*PatternReader, error) {
	if size < 0 {
		return nil, fmt.Errorf("fixture size %d is negative", size)
	}
	return &PatternReader{remaining: size}, nil
}

// Read fills p from the canonical byte stream.
func (reader *PatternReader) Read(buffer []byte) (int, error) {
	if len(buffer) == 0 {
		return 0, nil
	}
	if reader.remaining == 0 {
		return 0, io.EOF
	}

	count := int64(len(buffer))
	if count > reader.remaining {
		count = reader.remaining
	}
	for index := int64(0); index < count; index++ {
		value := reader.offset*31 + 17
		buffer[index] = byte(value & 0xff)
		reader.offset++
	}
	reader.remaining -= count
	return int(count), nil
}
