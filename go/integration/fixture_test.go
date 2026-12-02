package integration

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"io"
	"os"
	"testing"
)

func TestDeterministicFixtures(t *testing.T) {
	t.Parallel()

	expected := []struct {
		name   string
		size   int64
		sha256 string
	}{
		{"empty", 0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"},
		{"one-byte", 1, "4a64a107f0cb32536e5bce6c98c393db21cca7f4ea187ba8c4dca8b51d4ea80a"},
		{"50-kib", 51200, "0db85de6463a60cd5444e05ab95458d0e13744a303756a08b4d3db06db3eeea9"},
		{"5-mib", 5242880, "7a08184abed2d0db04944fbd5acc5652f5f52e604c02d525edb74a955bb0731b"},
		{"5-mib-plus-one", 5242881, "b89a1592dc5f653d45a3d7354b32786d765b711edbcbf2f1a320a1f06486fcd0"},
		{"32-mib", 33554432, "75f70fb5828f5ef1f98f142224ad27620b88f9fb684c720c1bc47162084d3663"},
	}

	fixtures, err := Fixtures()
	if err != nil {
		t.Fatalf("Fixtures(): %v", err)
	}
	if len(fixtures) != len(expected) {
		t.Fatalf("fixture count = %d, want %d", len(fixtures), len(expected))
	}

	for index, want := range expected {
		t.Run(want.name, func(t *testing.T) {
			t.Parallel()

			fixture := fixtures[index]
			if fixture.Name != want.name {
				t.Fatalf("name = %q, want %q", fixture.Name, want.name)
			}
			if fixture.Size != want.size {
				t.Fatalf("size = %d, want %d", fixture.Size, want.size)
			}
			if fixture.SHA256 != want.sha256 {
				t.Fatalf("sha256 = %q, want %q", fixture.SHA256, want.sha256)
			}

			reader, err := fixture.Open()
			if err != nil {
				t.Fatalf("Open(): %v", err)
			}
			hash := sha256.New()
			size, err := io.Copy(hash, reader)
			if err != nil {
				t.Fatalf("read fixture: %v", err)
			}
			if size != fixture.Size {
				t.Fatalf("read size = %d, want %d", size, fixture.Size)
			}
			actualHash := hex.EncodeToString(hash.Sum(nil))
			if actualHash != fixture.SHA256 {
				t.Fatalf("read sha256 = %q, want %q", actualHash, fixture.SHA256)
			}
		})
	}
}

func TestFixtureUnknownName(t *testing.T) {
	t.Parallel()

	_, err := FixtureByName("not-a-fixture")
	if err == nil {
		t.Fatal("FixtureByName returned nil error for unknown fixture")
	}
}

func TestFixtureManifestMatchesGoFixtures(t *testing.T) {
	t.Parallel()

	data, err := os.ReadFile("../../integration/fixtures/manifest.json")
	if err != nil {
		t.Fatalf("read fixture manifest: %v", err)
	}

	var manifest struct {
		Fixtures []Fixture `json:"fixtures"`
	}
	if err := json.Unmarshal(data, &manifest); err != nil {
		t.Fatalf("decode fixture manifest: %v", err)
	}
	fixtures, err := Fixtures()
	if err != nil {
		t.Fatalf("Fixtures(): %v", err)
	}
	if len(manifest.Fixtures) != len(fixtures) {
		t.Fatalf(
			"manifest fixture count = %d, want %d",
			len(manifest.Fixtures),
			len(fixtures),
		)
	}
	for index, fixture := range fixtures {
		manifestFixture := manifest.Fixtures[index]
		if manifestFixture != fixture {
			t.Errorf(
				"manifest fixture %d = %+v, want %+v",
				index,
				manifestFixture,
				fixture,
			)
		}
	}
}

func TestPatternReaderRejectsInvalidLimits(t *testing.T) {
	t.Parallel()

	tests := []int64{-1, -9223372036854775808}
	for _, limit := range tests {
		_, err := NewPatternReader(limit)
		if err == nil {
			t.Errorf("NewPatternReader(%d) returned nil error", limit)
		}
	}
}

func TestPatternReaderEmptyBuffer(t *testing.T) {
	t.Parallel()

	reader, err := NewPatternReader(1)
	if err != nil {
		t.Fatalf("NewPatternReader(): %v", err)
	}
	count, err := reader.Read(nil)
	if err != nil {
		t.Fatalf("Read(nil): %v", err)
	}
	if count != 0 {
		t.Fatalf("Read(nil) = %d, want 0", count)
	}
}
