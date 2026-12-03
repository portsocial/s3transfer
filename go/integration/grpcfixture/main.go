package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"net"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	transferpb "github.com/portsocial/s3transfer/go/gen/s3transfer/v1"
	"github.com/portsocial/s3transfer/go/protocol"
	"github.com/portsocial/s3transfer/go/server"
	"github.com/portsocial/s3transfer/go/signing"
)

func main() {
	webListen := flag.String("web-listen", "", "optional loopback gRPC-Web address")
	webOrigin := flag.String("web-origin", "", "exact allowed browser origin")
	flag.Parse()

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
		MaximumPartCount:    10_000,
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
	webServer := &http.Server{ReadHeaderTimeout: 5 * time.Second}
	var webListener net.Listener
	if *webListen != "" {
		if !fixtureLoopbackAddress(*webListen) || *webOrigin == "" {
			panic("gRPC-Web fixture requires a loopback listener and exact origin")
		}
		webListener, err = net.Listen("tcp", *webListen)
		if err != nil {
			panic(err)
		}
		handler, err := server.NewGRPCWebHandler(
			grpcServer,
			server.GRPCTransportConfig{AllowedWebOrigins: []string{*webOrigin}},
		)
		if err != nil {
			panic(err)
		}
		webServer.Addr = *webListen
		webServer.Handler = handler
	}
	fmt.Println(listener.Addr().String())
	serverErrors := make(chan error, 2)
	go func() {
		serverErrors <- grpcServer.Serve(listener)
	}()
	if webListener != nil {
		go func() {
			serverErrors <- webServer.Serve(webListener)
		}()
	}
	shutdown := make(chan os.Signal, 1)
	signal.Notify(shutdown, syscall.SIGINT, syscall.SIGTERM)
	var servingFailure error
	select {
	case <-shutdown:
	case err := <-serverErrors:
		if err != nil && !errors.Is(err, http.ErrServerClosed) {
			servingFailure = err
		}
	}
	grpcServer.GracefulStop()
	_ = webServer.Close()
	if servingFailure != nil {
		fmt.Fprintln(os.Stderr, servingFailure)
		os.Exit(1)
	}
}

func fixtureLoopbackAddress(address string) bool {
	host, _, err := net.SplitHostPort(address)
	return err == nil && net.ParseIP(strings.Trim(host, "[]")).IsLoopback()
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
