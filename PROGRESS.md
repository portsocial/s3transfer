# Project progress

## Shared coding-agent skills

- [x] Identified the project’s existing `.agents/skills` directory and `skills-lock.json`. The working tree already had a change to `mise.toml`.
- [x] Installed the eight pinned upstream skills into a temporary staging checkout using Skills CLI 1.10.0. All staged files match the reviewed snapshots byte for byte, and the 25 existing lock entries are intact.
- [x] Validated the staged local mise skill and matched the four upstream license texts to their source commits.
- [x] Copied the eight pinned upstream skills and four upstream license texts into `.agents/`.
- [x] Added the validated project-local mise skill based on the official CLI and trust documentation.
- [x] Recorded the eight upstream commit pins in `skills-lock.json` and added relative directory links for Claude Code, Continue, Roo Code, and Windsurf.
- [x] Verified the installed files match staging byte for byte, the links resolve to the shared directory, the 25 existing lock entries are intact, and the prior `mise.toml` edit is preserved.
- [x] Confirmed Skills CLI 1.10.0 lists all nine new skills at project scope. The eight upstream skills are tracked by the CLI lockfile. The repository owns the mise skill directly.

The shared directory holds the authoritative skill files. Claude Code, Continue, Roo Code, and Windsurf discovery paths refer to those files. `AGENTS.md` points agents to the shared files for direct reading when they use another discovery convention. Upstream license texts are stored alongside the skills, and the pinned bundles are byte-for-byte identical to their source commits.

The mise skill passed frontmatter validation, and `git diff --check` passed. Verification covered files and discovery paths. Individual agent sessions did not run the skills. No installation work remains.
