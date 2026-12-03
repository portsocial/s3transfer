package main

import (
	"context"
	"crypto/tls"
	"errors"
	"flag"
	"fmt"
	"log"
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
	if err := run(); err != nil {
		log.Printf("s3transfer server failed: %v", err)
		os.Exit(1)
	}
}

func run() error {
	var config cliConfig
	flag.StringVar(&config.listen, "listen", "127.0.0.1:50051", "native gRPC listen address")
	flag.StringVar(&config.webListen, "web-listen", "127.0.0.1:50052", "gRPC-Web listen address")
	flag.StringVar(&config.webOrigin, "web-origin", "", "allowed gRPC-Web origin")
	flag.StringVar(&config.bucket, "bucket", "", "S3 bucket")
	flag.StringVar(&config.endpoint, "endpoint", "", "S3-compatible endpoint")
	flag.StringVar(&config.region, "region", "us-east-1", "S3 region")
	flag.StringVar(&config.tlsCert, "tls-cert", "", "TLS certificate path")
	flag.StringVar(&config.tlsKey, "tls-key", "", "TLS private key path")
	flag.BoolVar(&config.insecureLoopback, "insecure-loopback", false, "allow plaintext only on loopback listeners")
	flag.Parse()

	if config.bucket == "" || config.endpoint == "" {
		return errors.New("bucket and endpoint are required")
	}
	if !loopbackAddress(config.listen) || !loopbackAddress(config.webListen) {
		return errors.New("reference server allow-all authorizer requires loopback native and web addresses")
	}
	if !config.insecureLoopback && (config.tlsCert == "" || config.tlsKey == "") {
		return errors.New("tls-cert and tls-key are required unless insecure loopback mode is explicit")
	}

	s3Client, presigner, err := signing.NewSDKClient(signing.ClientConfig{
		Endpoint:              config.endpoint,
		Region:                config.region,
		AccessKeyID:           os.Getenv("AWS_ACCESS_KEY_ID"),
		SecretKey:             os.Getenv("AWS_SECRET_ACCESS_KEY"),
		AllowInsecureLoopback: config.insecureLoopback,
		UsePathStyle:          true,
	})
	if err != nil {
		return fmt.Errorf("create S3 client: %w", err)
	}
	backend, err := signing.NewService(
		s3Client,
		presigner,
		signing.Config{
			Bucket:            config.bucket,
			Lease:             10 * time.Minute,
			PartSize:          16 * 1024 * 1024,
			MaximumPartCount:  10_000,
			MaximumObjectSize: 5 * 1024 * 1024 * 1024 * 1024,
			EndpointPolicy: protocol.EndpointPolicy{
				AllowInsecureLoopback: config.insecureLoopback,
			},
			StateStore: signing.NewMemoryTransferStateStore(),
		},
	)
	if err != nil {
		return fmt.Errorf("create signing service: %w", err)
	}
	transferService, err := server.NewTransferService(server.Config{
		Backend:             backend,
		Authorizer:          allowReferenceAuthorizer{},
		Transfers:           server.NewMemoryTransferStore(),
		Keys:                server.NewMemoryEncryptionKeyStore(),
		MultipartThreshold:  32 * 1024 * 1024,
		EncryptionChunkSize: 64 * 1024,
		InitialPartBatch:    32,
		DefaultPartSize:     16 * 1024 * 1024,
		MaximumObjectSize:   5 * 1024 * 1024 * 1024 * 1024,
		MaximumPartCount:    10_000,
	})
	if err != nil {
		return fmt.Errorf("create transfer service: %w", err)
	}

	transportConfig := server.GRPCTransportConfig{
		AllowInsecure:      config.insecureLoopback,
		RPCDeadline:        30 * time.Second,
		MaximumMessageSize: 1024 * 1024,
		AllowedWebOrigins:  []string{config.webOrigin},
	}
	if !config.insecureLoopback {
		certificate, err := tls.LoadX509KeyPair(config.tlsCert, config.tlsKey)
		if err != nil {
			return fmt.Errorf("load TLS identity: %w", err)
		}
		transportConfig.TLSConfig = &tls.Config{
			MinVersion:   tls.VersionTLS12,
			Certificates: []tls.Certificate{certificate},
		}
	}
	grpcServer, err := server.NewGRPCServer(transportConfig)
	if err != nil {
		return fmt.Errorf("create gRPC server: %w", err)
	}
	transferpb.RegisterTransferServiceServer(grpcServer, transferService)
	webHandler, err := server.NewGRPCWebHandler(grpcServer, transportConfig)
	if err != nil {
		return fmt.Errorf("create gRPC-Web handler: %w", err)
	}

	nativeListener, err := net.Listen("tcp", config.listen)
	if err != nil {
		return fmt.Errorf("listen for native gRPC: %w", err)
	}
	httpServer := &http.Server{
		Addr:              config.webListen,
		Handler:           webHandler,
		ReadHeaderTimeout: 5 * time.Second,
	}

	grpcErrors := make(chan error, 1)
	webErrors := make(chan error, 1)
	go func() {
		grpcErrors <- grpcServer.Serve(nativeListener)
	}()
	go func() {
		if config.insecureLoopback {
			webErrors <- httpServer.ListenAndServe()
			return
		}
		webErrors <- httpServer.ListenAndServeTLS(config.tlsCert, config.tlsKey)
	}()

	shutdown := make(chan os.Signal, 1)
	signal.Notify(shutdown, syscall.SIGINT, syscall.SIGTERM)
	select {
	case <-shutdown:
	case err := <-grpcErrors:
		if err != nil {
			return fmt.Errorf("native gRPC server: %w", err)
		}
	case err := <-webErrors:
		if err != nil && !errors.Is(err, http.ErrServerClosed) {
			return fmt.Errorf("gRPC-Web server: %w", err)
		}
	}

	grpcServer.GracefulStop()
	shutdownContext, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	return httpServer.Shutdown(shutdownContext)
}

type cliConfig struct {
	listen           string
	webListen        string
	webOrigin        string
	bucket           string
	endpoint         string
	region           string
	tlsCert          string
	tlsKey           string
	insecureLoopback bool
}

func loopbackAddress(address string) bool {
	host, _, err := net.SplitHostPort(address)
	return err == nil && (host == "localhost" || net.ParseIP(strings.Trim(host, "[]")).IsLoopback())
}

type allowReferenceAuthorizer struct{}

func (allowReferenceAuthorizer) Authorize(
	context.Context,
	server.AuthorizationRequest,
) error {
	return nil
}
