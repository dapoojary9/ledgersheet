# Configured Hook Triggers & Guardrails

This document outlines the active hook lifecycle configured for Claude Code (`settings.json`). These hooks enforce security, context integrity, and verification gates across tool executions and session events.

---

## 1. `PreToolUse` (Before Read, Write, or Edit Operations)
Runs synchronously before a tool executes. If a guard detects a policy violation or unsafe operation, it blocks the action before any file or state is modified.

| Hook Script | Target Operation | Purpose |
| :--- | :--- | :--- |
| **`gsd-prompt-guard.js`** | Prompts / Inputs | Scans incoming payloads and file contents for prompt injection patterns before execution. |
| **`gsd-read-guard.js`** | `Read` | Validates read operations to block unauthorized access to sensitive files (e.g., `.env`, secrets, credentials). |
| **`gsd-workflow-guard.js`** | Workflow / State | Ensures operations follow required project workflow rules and prevents out-of-order or destructive steps. |
| **`gsd-write-guard.js`** | `Write` / `Edit` | Validates file modifications to prevent unauthorized overwrites, test tampering, or edits to protected paths. |

---

## 2. `PostToolUse` (After Tool Operations)
Runs immediately after a tool completes to audit outputs, update project metadata, and validate changes.

| Hook Script | Trigger Context | Purpose |
| :--- | :--- | :--- |
| **`gsd-context-monitor.js`** | All / Context tools | Tracks context window usage and state drift across tool calls. |
| **`gsd-read-injection-scanner.js`** | `Read` / Fetch outputs | Scans newly read file contents or external outputs for hidden prompt injection payloads. |
| **`gsd-graphify-update.sh`** | File modifications | Updates the local codebase dependency/knowledge graph to reflect recent code changes. |
| **`gsd-validate-commit.sh`** | Git / Commit actions | Verifies commit hygiene, diff validity, and quality checks after commit operations. |

---

## 3. Session & Lifecycle Events
Runs at key agent lifecycle boundaries to initialize state, preserve context, reload configuration, and verify completion.

| Lifecycle Event | Purpose |
| :--- | :--- |
| **`SessionStart`** | Runs initialization checks, loads environment context, and prepares session state when Claude Code starts. |
| **`Stop`** | Runs final verification gates (diffs, linters, builds, tests) before allowing the agent to finish a turn or claim completion. |
| **`PreCompact`** | Executes before automatic context compaction to preserve critical state, task progress, or memory anchors. |
| **FileChanged** | Watches configuration or rule files and triggers an automatic config reload when settings change. |

---

## ## Enforce Reality

Stop hooks: Run your test suite, typecheck, or build before letting Claude finish a turn; if checks fail, return a blocking error so it has to keep working.

Post-edit verification hooks: Check git diff / working-tree changes after Edit or Write calls to catch no-op edits, wrong-file edits, or "already done" claims that didn't actually land.

Danger / secret blockers: Block risky commands (rm -rf, hard resets, force pushes, DB drops) or sensitive file reads/writes via hooks and deny rules.

---

## ## Put Non-Negotiable

No evidence, no "done": Require exact commands run, raw pass/fail output, and file paths touched before marking any item complete.

Reproduce before fixing: Require reproducing a bug or failure before editing code.

Contract vs. scratchpad separation: Keep specs/acceptance criteria read-only (or separate from mutable progress logs) so the agent can't quietly weaken requirements to pass.

Explicit blockers over guessing: Tell it to report what failed or is missing instead of inventing workarounds.

---

## ## Tighten Permissions and Review Diffs

Audit active rules with /permissions (evaluated deny → ask → allow).

Avoid bypassing approvals blindly on high-risk tasks—pushing "just handle it without asking" increases corner-cutting.

Add a verification slash command/workflow that cross-checks git status, recent commits, builds, and tests against whatever Claude claimed.

---

## ## Execution Notes

* **Local CLI (`claude`):** All `.js` and `.sh` hooks execute automatically according to `.claude/settings.json`. (On Windows, ensure Git Bash or WSL is available in `PATH` so `.sh` hooks execute cleanly.)

* **Sandboxed / GUI Wrappers (e.g., T3 Code):** Local hooks are disabled by the host environment; rely on `CLAUDE.md` instructions for behavioral enforcement in those sessions.

## ## Permissions Deny Rules

```json
"permissions": {
  "deny": [
    "Read(.env*)",
    "Read(*.secret*)",
    "Write(SECRET*)",
    "Bash|rm -rf",
    "git hard-reset",
    "force push"
  ],
  "allow": [
    "Read(.planning/*)",
    "Edit(.planning/*)",
    "Read(STATE.md)",
    "Edit(STATE.md)",
    "Build",
    "Test",
    "Lint"
  ]
}
```

## ## Verification Workflow (`/verify`)

```
1. Run: `npm run build` + `npm test` + `npm run lint`
2. If ANY fail → BLOCK finish until fixed
3. Run: `git diff HEAD` and show raw output
4. If diff is empty OR contains no-ops → BLOCK finish
5. Check: `git status --short` - show only changed files
6. Report: All 3 results before marking complete
```

## ## Required Before Any Code Change

```
✓ Bug is reproducible
✓ Tests exist for the bug area
✓ `git diff` shows exact changes
✓ Build passes with changes
✓ Related tests pass
✓ No protected files (.env, secrets) modified without explicit permission
```