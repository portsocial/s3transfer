# AGENTS.md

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
