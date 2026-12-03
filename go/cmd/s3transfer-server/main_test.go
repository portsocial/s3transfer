package main

import "testing"

func TestLoopbackAddress(t *testing.T) {
	t.Parallel()

	for _, address := range []string{
		"127.0.0.1:50051",
		"127.42.0.1:50051",
		"[::1]:50051",
		"localhost:50051",
	} {
		if !loopbackAddress(address) {
			t.Errorf("loopbackAddress(%q) = false", address)
		}
	}
	for _, address := range []string{
		"0.0.0.0:50051",
		":50051",
		"192.0.2.10:50051",
		"example.test:50051",
	} {
		if loopbackAddress(address) {
			t.Errorf("loopbackAddress(%q) = true", address)
		}
	}
}
