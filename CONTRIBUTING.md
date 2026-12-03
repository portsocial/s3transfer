# Contributing

1. Use the project-pinned toolchain:
   `mise exec -- <command>`.
2. Keep changes focused and covered by tests.
3. Run the affected package's formatting, analysis, lint, and test commands.
4. Run protobuf formatting/linting after schema changes:
   `mise exec -- buf format -w && mise exec -- buf lint`.
5. Do not commit credentials, presigned URLs, encryption keys, generated build
   output, or secrets.
6. Record externally visible changes in `CHANGELOG.md`.
7. Keep `PROGRESS.md` resumable and update verification evidence after major
   milestones.

See `docs/architecture.md` and `docs/backend-protocol.md` before changing public
contracts.

Run `mise run lint:go` to lint all Go packages. CI runs the same task as part of
`mise run verify:unit`.

## Run GitHub Actions locally

On Linux with Docker and `act` installed, run all five jobs from the repository
root with `mise run ci:act`. The task runs every job and exits with an error if
any job fails.

To run jobs individually, use the commands below from the repository root in
Bash. Both approaches use a writable action cache for the session and disable
workflow cache uploads to avoid storing large toolchain archives locally.

```bash
act_cache=$(mktemp -d)
act_args=(--action-cache-path "$act_cache" --no-cache-server
  -P ubuntu-latest=catthehacker/ubuntu:act-latest)

act push "${act_args[@]}" -W .github/workflows/ci.yml -j verify
act push "${act_args[@]}" -W .github/workflows/ci.yml -j browser \
  --container-daemon-socket -
act push "${act_args[@]}" -W .github/workflows/ci.yml -j android
act push "${act_args[@]}" -W .github/workflows/ci.yml -j integration \
  --network host --env TESTCONTAINERS_HOST_OVERRIDE=127.0.0.1
act workflow_dispatch "${act_args[@]}" -W .github/workflows/release-dry-run.yml -j publish
```

The integration job uses the local Docker socket and the Linux host network so
the signing tests can reach published provider ports on loopback. The browser
job uses a root-container Chrome preset and runs without the Docker socket.
