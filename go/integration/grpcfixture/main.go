package main

import (
	"context"
	"fmt"
	"net"
	"os"
	"os/signal"
	"syscall"
	"time"

	transferpb "github.com/portsocial/s3transfer/go/gen/s3transfer/v1"
	"github.com/portsocial/s3transfer/go/protocol"
	"github.com/portsocial/s3transfer/go/server"
	"github.com/portsocial/s3transfer/go/signing"
)

func main() {
	service, err := server.NewTransferService(server.Config{
		Backend:             fixtureBackend{},
		Authorizer:          fixtureAuthorizer{},
		Transfers:           server.NewMemoryTransferStore(),
		Keys:                server.NewMemoryEncryptionKeyStore(),
		MultipartThreshold:  5 * 1024 * 1024,
		EncryptionChunkSize: 64 * 1024,
		InitialPartBatch:    4,
		DefaultPartSize:     16 * 1024 * 1024,
		MaximumObjectSize:   32 * 1024 * 1024,
		MaximumPartCount:    1000,
	})
	if err != nil {
		panic(err)
	}
	grpcServer, err := server.NewGRPCServer(server.GRPCTransportConfig{
		AllowInsecure: true,
		RPCDeadline:   5 * time.Second,
	})
	if err != nil {
		panic(err)
	}
	transferpb.RegisterTransferServiceServer(grpcServer, service)
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		panic(err)
	}
	fmt.Println(listener.Addr().String())
	go func() {
		if err := grpcServer.Serve(listener); err != nil {
			fmt.Fprintln(os.Stderr, err)
		}
	}()
	shutdown := make(chan os.Signal, 1)
	signal.Notify(shutdown, syscall.SIGINT, syscall.SIGTERM)
	<-shutdown
	grpcServer.GracefulStop()
}

type fixtureAuthorizer struct{}

func (fixtureAuthorizer) Authorize(context.Context, server.AuthorizationRequest) error {
	return nil
}

type fixtureBackend struct{}

func (fixtureBackend) PresignPut(
	context.Context,
	string,
	*uint64,
	string,
) (protocol.SignedRequest, error) {
	return request(protocol.MethodPut), nil
}

func (fixtureBackend) PresignGet(
	context.Context,
	string,
	string,
) (protocol.SignedRequest, error) {
	return request(protocol.MethodGet), nil
}

func (fixtureBackend) CreateMultipart(
	context.Context,
	protocol.UploadIntent,
) (signing.MultipartUpload, error) {
	return signing.MultipartUpload{}, fmt.Errorf("multipart unavailable in fixture")
}

func (fixtureBackend) PresignParts(
	context.Context,
	string,
	string,
	[]uint32,
) ([]signing.PartAuthorization, error) {
	return nil, fmt.Errorf("multipart unavailable in fixture")
}

func (fixtureBackend) ListParts(
	context.Context,
	string,
	string,
) ([]protocol.UploadedPart, error) {
	return nil, fmt.Errorf("multipart unavailable in fixture")
}

func (fixtureBackend) CompleteMultipart(
	context.Context,
	string,
	string,
	[]protocol.UploadedPart,
) (signing.Completion, error) {
	return signing.Completion{}, fmt.Errorf("multipart unavailable in fixture")
}

func (fixtureBackend) AbortMultipart(context.Context, string, string) error {
	return fmt.Errorf("multipart unavailable in fixture")
}

func request(method protocol.Method) protocol.SignedRequest {
	return protocol.SignedRequest{
		URL:       "https://storage.example.test/fixture?signature=opaque",
		Method:    method,
		Headers:   []protocol.Header{{Name: "x-fixture", Value: "signed"}},
		ExpiresAt: time.Now().Add(time.Hour),
	}
}
