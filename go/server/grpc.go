package server

import (
	"context"
	"crypto/tls"
	"fmt"
	"net/http"
	"time"

	"github.com/improbable-eng/grpc-web/go/grpcweb"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials"
)

const defaultMaximumRPCMessageSize = 4 * 1024 * 1024

// GRPCTransportConfig controls native gRPC and browser gRPC-Web transport.
type GRPCTransportConfig struct {
	TLSConfig          *tls.Config
	AllowInsecure      bool
	MaximumMessageSize int
	RPCDeadline        time.Duration
	AllowedWebOrigins  []string
}

// NewGRPCServer creates a secure native gRPC server. Plaintext requires
// explicit local-test opt-in.
func NewGRPCServer(config GRPCTransportConfig) (*grpc.Server, error) {
	options := []grpc.ServerOption{}
	if config.TLSConfig != nil {
		options = append(options, grpc.Creds(
			credentials.NewTLS(config.TLSConfig.Clone()),
		))
	} else if !config.AllowInsecure {
		return nil, fmt.Errorf(
			"new gRPC server: TLS is required unless insecure local mode is explicit",
		)
	}

	maximumMessageSize := config.MaximumMessageSize
	if maximumMessageSize == 0 {
		maximumMessageSize = defaultMaximumRPCMessageSize
	}
	if maximumMessageSize < 1 {
		return nil, fmt.Errorf("new gRPC server: maximum message size is invalid")
	}
	options = append(
		options,
		grpc.MaxRecvMsgSize(maximumMessageSize),
		grpc.MaxSendMsgSize(maximumMessageSize),
	)
	if config.RPCDeadline > 0 {
		options = append(options, grpc.UnaryInterceptor(
			unaryDeadlineInterceptor(config.RPCDeadline),
		))
	}
	return grpc.NewServer(options...), nil
}

// NewGRPCWebHandler wraps a native gRPC server for browser-compatible
// gRPC-Web. Origins are denied unless listed explicitly.
func NewGRPCWebHandler(
	server *grpc.Server,
	config GRPCTransportConfig,
) (http.Handler, error) {
	if server == nil {
		return nil, fmt.Errorf("new gRPC-Web handler: gRPC server is required")
	}
	wrapped := grpcweb.WrapServer(
		server,
		grpcweb.WithOriginFunc(
			grpcWebOriginPolicy(config.AllowedWebOrigins),
		),
	)
	originAllowed := grpcWebOriginPolicy(config.AllowedWebOrigins)
	return http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		origin := request.Header.Get("Origin")
		if origin != "" && !originAllowed(origin) {
			http.Error(writer, "origin not allowed", http.StatusForbidden)
			return
		}
		if !wrapped.IsGrpcWebRequest(request) &&
			!wrapped.IsAcceptableGrpcCorsRequest(request) {
			http.Error(writer, "gRPC-Web request required", http.StatusUnsupportedMediaType)
			return
		}
		wrapped.ServeHTTP(writer, request)
	}), nil
}

func grpcWebOriginPolicy(allowed []string) func(string) bool {
	origins := make(map[string]struct{}, len(allowed))
	for _, origin := range allowed {
		origins[origin] = struct{}{}
	}
	return func(origin string) bool {
		_, found := origins[origin]
		return found
	}
}

func unaryDeadlineInterceptor(timeout time.Duration) grpc.UnaryServerInterceptor {
	return func(
		ctx context.Context,
		request any,
		info *grpc.UnaryServerInfo,
		handler grpc.UnaryHandler,
	) (any, error) {
		timeoutContext, cancel := context.WithTimeout(ctx, timeout)
		defer cancel()
		return handler(timeoutContext, request)
	}
}
