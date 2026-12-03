# AGENTS.md

## Tool Usage and Context Optimization

### Core principles

- Prioritize correctness, security, completeness, maintainability, and code quality over token savings.
- Automatically use the configured tools when appropriate, without requiring the user to request them explicitly. Do not force tool usage when native tools are more suitable or efficient.
- Optimize context consumption without reducing necessary reasoning, investigation, testing, or verification.
- Prefer targeted retrieval and reversible filtering over irreversible summarization or truncation. Preserve access to original source code and raw output.
- Avoid redundant tool calls, overlapping processing, and unnecessary context loading.
- Follow applicable repository instructions and tool permissions. Do not disclose secrets or send sensitive project data to external services without authorization.

### Serena — Semantic code navigation

- Prefer Serena for symbol discovery, reference tracking, semantic code navigation, and symbol-level editing when supported by the project language.
- Retrieve relevant symbols and their references before reading entire files when targeted retrieval is sufficient.
- Read complete files, configuration, tests, and related code whenever surrounding context is necessary to understand behavior or safely implement changes.
- Use native search and filesystem tools for unsupported languages, dynamic dependencies, generated code, non-code files, stale indexes, or incomplete semantic results.
- Verify affected references and behavior after structural changes; do not assume semantic analysis captures every dependency.

### Context7 — Library and API documentation

- Use Context7 automatically when current or version-specific documentation for external libraries, frameworks, SDKs, or APIs is needed.
- Determine the project's installed dependency versions from manifests, lockfiles, or the environment and retrieve matching documentation whenever possible.
- Prefer targeted documentation queries over broad retrieval.
- Cross-check critical or ambiguous behavior against official documentation, installed source code, or tests when necessary. Do not assume retrieved documentation is complete or version-correct.
- Avoid documentation lookups for routine language features or APIs whose behavior is already established by the project. Do not include secrets or proprietary source code in external queries.

### Context Mode — Large outputs and context management

- Prefer Context Mode for large or potentially verbose tool outputs, logs, documents, datasets, and multi-step data processing when supported.
- Process and filter large outputs outside the model context where practical; retrieve only the relevant results while preserving the original information when possible.
- Search stored output for relevant details and retrieve broader or original output whenever results are ambiguous, incomplete, unexpected, or insufficient for reliable diagnosis.
- Do not treat summaries or filtered results as exhaustive. Use native tools when exact output, interactive behavior, or unsupported operations require them.

### RTK — Terminal output optimization

- Use RTK for supported terminal commands when it improves efficiency without compromising the task.
- If automatic RTK hooks or command routing are active, allow them to handle supported commands; avoid wrapping commands redundantly. Otherwise, use RTK explicitly when appropriate.
- Prefer original, unfiltered commands when investigating unexpected failures, subtle warnings, security-sensitive changes, or any situation requiring complete output or exact machine-readable data.
- Do not alter command semantics, exit-status handling, pipelines, or required output formats merely to save tokens.

### Tool coordination and verification

- Use Serena for semantic source navigation, Context7 for external documentation, Context Mode for large-output processing and retrieval, and RTK for supported terminal-output filtering.
- Avoid passing the same output through multiple optimization layers unless there is a clear benefit. Use native tools directly for small, straightforward operations.
- If an optimization tool is unavailable, unsupported, unreliable, or returns insufficient information, fall back to the appropriate native tool and continue the task.
- Escalate from targeted or filtered information to full source or raw output whenever uncertainty could materially affect correctness.
- Perform all necessary tests, builds, linting, type checks, and other verification appropriate to the change. Never skip required validation to reduce token usage.
- Report material limitations, unresolved uncertainty, and verification failures that affect the result. Do not claim a tool was used or a check passed unless it actually occurred.

## Execution Continuity and Recovery

All implementation tasks must be resumable after unexpected interruptions, usage limits, context compaction or session restarts.

- Maintain an up-to-date PROGRESS.md file throughout execution.
- Break complex implementations into independently verifiable milestones.
- Record completed tasks, partially completed tasks and remaining work.
- Record significant architectural decisions and their rationale.
- Record test results, known issues and unresolved blockers.
- Update progress after every significant implementation milestone and before risky operations.
- Preserve existing valid code and user modifications.
- When resuming interrupted execution, inspect the repository and reconcile its actual state with the implementation plan.
- Never repeat completed work unnecessarily.
- Never mark a task as completed without verification.

The repository's specification, implementation plan, progress records and actual source code must serve as durable project memory. Conversation history alone must not be required to recover execution.

## Shared Agent Skills

Project skills live in `.agents/skills/`. If your coding agent does not discover that directory, open the relevant `SKILL.md` there directly and follow its relative references from the same directory.

Use the repository's pinned toolchain when following skill examples. Keep normal approval boundaries for shell commands, downloads, repository trust and external uploads. For Buf generation, use the project's pinned generators. Confirm the destination and schema-sharing scope before using remote generation or publishing schemas.
