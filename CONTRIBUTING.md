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
