# Security

Do not open public issues containing credentials, encryption keys, presigned
URLs, private object identifiers, or exploitable reports.

Use the repository's private security reporting mechanism when it is available.
Otherwise contact the maintainers through a private channel before disclosure.

The project treats clients as untrusted, never distributes S3 credentials, uses
HTTPS/TLS by default, requires explicit opt-in for local insecure testing, and
does not log presigned query data or encryption keys.

See `docs/encryption-format.md` for the cryptographic container's threat model
and limitations. It is not represented as independently audited.
