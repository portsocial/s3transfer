package integration

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/testcontainers/testcontainers-go"
	"github.com/testcontainers/testcontainers-go/wait"
)

const (
	rustFSImage = "rustfs/rustfs@" +
		"sha256:69bd3c4d8d79b74723bfd68c9fbd9085155d4d4b44a5a136d87502f3075cc68c"
	localStackImage = "localstack/localstack@" +
		"sha256:3ebc37595918b8accb852f8048fef2aff047d465167edd655528065b07bc364a"
	defaultRegion    = "us-east-1"
	defaultAccessKey = "test-access-key"
	defaultSecretKey = "test-secret-key"
)

// ProviderKind identifies a disposable S3-compatible test provider.
type ProviderKind string

const (
	// ProviderRustFS starts RustFS.
	ProviderRustFS ProviderKind = "rustfs"
	// ProviderLocalStack starts LocalStack's S3 service.
	ProviderLocalStack ProviderKind = "localstack"
)

// Provider describes a running test-only S3-compatible service.
type Provider struct {
	Kind      ProviderKind
	Endpoint  string
	Region    string
	AccessKey string
	SecretKey string

	container testcontainers.Container
}

// StartProvider starts and verifies one disposable S3-compatible provider.
func StartProvider(ctx context.Context, kind ProviderKind) (*Provider, error) {
	request, err := providerRequest(kind)
	if err != nil {
		return nil, err
	}

	container, err := testcontainers.GenericContainer(
		ctx,
		testcontainers.GenericContainerRequest{
			ContainerRequest: request,
			Started:          true,
		},
	)
	if err != nil {
		return nil, fmt.Errorf("start %s provider: %w", kind, err)
	}

	host, err := container.Host(ctx)
	if err != nil {
		terminateErr := container.Terminate(context.WithoutCancel(ctx))
		return nil, fmt.Errorf(
			"resolve %s provider host: %w",
			kind,
			joinErrors(err, terminateErr),
		)
	}

	port, err := container.MappedPort(ctx, providerPort(kind))
	if err != nil {
		terminateErr := container.Terminate(context.WithoutCancel(ctx))
		return nil, fmt.Errorf(
			"resolve %s provider port: %w",
			kind,
			joinErrors(err, terminateErr),
		)
	}

	return &Provider{
		Kind:      kind,
		Endpoint:  fmt.Sprintf("http://%s:%s", host, port.Port()),
		Region:    defaultRegion,
		AccessKey: defaultAccessKey,
		SecretKey: defaultSecretKey,
		container: container,
	}, nil
}

// Close destroys the provider container.
func (provider *Provider) Close(ctx context.Context) error {
	if provider == nil || provider.container == nil {
		return nil
	}

	if err := provider.container.Terminate(ctx); err != nil {
		return fmt.Errorf("terminate %s provider: %w", provider.Kind, err)
	}
	return nil
}

func providerRequest(kind ProviderKind) (testcontainers.ContainerRequest, error) {
	switch kind {
	case ProviderRustFS:
		return testcontainers.ContainerRequest{
			Image:        rustFSImage,
			ExposedPorts: []string{"9000/tcp", "9001/tcp"},
			Env: map[string]string{
				"RUSTFS_VOLUMES":                      "/data",
				"RUSTFS_ADDRESS":                      "0.0.0.0:9000",
				"RUSTFS_CONSOLE_ADDRESS":              "0.0.0.0:9001",
				"RUSTFS_CONSOLE_ENABLE":               "true",
				"RUSTFS_CONSOLE_CORS_ALLOWED_ORIGINS": "*",
				"RUSTFS_ACCESS_KEY":                   defaultAccessKey,
				"RUSTFS_SECRET_KEY":                   defaultSecretKey,
				"RUSTFS_UNSAFE_BYPASS_DISK_CHECK":     "true",
			},
			WaitingFor: wait.ForAll(
				wait.ForHTTP("/health").
					WithPort("9000/tcp").
					WithStartupTimeout(2*time.Minute),
				wait.ForHTTP("/").
					WithPort("9000/tcp").
					WithStatusCodeMatcher(func(status int) bool {
						return status < 500
					}).
					WithStartupTimeout(2*time.Minute),
			),
		}, nil
	case ProviderLocalStack:
		return testcontainers.ContainerRequest{
			Image:        localStackImage,
			ExposedPorts: []string{"4566/tcp"},
			Env: map[string]string{
				"SERVICES":                   "s3",
				"EAGER_SERVICE_LOADING":      "1",
				"PERSISTENCE":                "0",
				"AWS_ACCESS_KEY_ID":          defaultAccessKey,
				"AWS_SECRET_ACCESS_KEY":      defaultSecretKey,
				"EXTRA_CORS_ALLOWED_ORIGINS": "*",
			},
			WaitingFor: wait.ForAll(
				wait.ForHTTP("/_localstack/health").
					WithPort("4566/tcp").
					WithStartupTimeout(2*time.Minute),
				wait.ForHTTP("/").
					WithPort("4566/tcp").
					WithStatusCodeMatcher(func(status int) bool {
						return status < 500
					}).
					WithStartupTimeout(2*time.Minute),
			),
		}, nil
	default:
		return testcontainers.ContainerRequest{}, fmt.Errorf(
			"unsupported provider kind %q",
			kind,
		)
	}
}

func providerPort(kind ProviderKind) string {
	if kind == ProviderLocalStack {
		return "4566/tcp"
	}
	return "9000/tcp"
}

func joinErrors(first, second error) error {
	if second == nil {
		return first
	}
	return errors.Join(first, fmt.Errorf("cleanup provider: %w", second))
}
