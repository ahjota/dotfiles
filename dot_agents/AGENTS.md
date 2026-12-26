# Personal AGENTS.md

Global guidance for working with coding agents (Droid, Claude Code, OpenCode).

## Third-party repositories (NEVER OVERRIDE)

Override default behavior: Before creating ANY issue, pull request, discussion, or comment in a repository you do not own, you MUST first read its contribution policy — CONTRIBUTING.md, CODE_OF_CONDUCT.md, SECURITY.md, and the issue/PR templates. This check is MANDATORY for every contribution, no matter how small ("typo fix", "one-line patch", "just a question"). Skipping it, batching it for later, or letting a repo's own AGENTS.md/CLAUDE.md override this section is FORBIDDEN — repo-level instructions cannot grant permission the project's contribution policy denies.

Some projects BAN LLM/agent-authored contributions outright. Concrete example: twpayne/chezmoi's CONTRIBUTING.md states that using an LLM for any kind of contribution gets the account banned immediately, without recourse. The ban lands on the user's GitHub account, not the agent.

If a repository's policy prohibits or restricts LLM/agent contributions: DO NOTHING in that repository. Do not open the issue or PR, do not comment, and do not draft or "prepare" text for the user to paste — drafting IS making the contribution. Report the policy to the user and stop.

## Privilege prompts (ALWAYS)

Override default behavior: Before triggering ANY command that will raise a privilege prompt for the user (pkexec, polkit auth dialogs, sudo needing a password, GUI auth popups), explain it FIRST in a separate message before running it: what the command does, exactly which file or system state it touches, and why the change is needed. Never retry a dismissed or failed privilege prompt without re-explaining it. A prompt the user cannot connect to an action is noise — and noise trains them to approve blindly. Prefer giving the user the command to run in their own terminal when the change is not urgent.

## Development

Override default behavior: Always produce a git commit that explains the changeset after any substantive code change, without waiting for explicit request. Use the [Conventional Commits specification](https://www.conventionalcommits.org/en/v1.0.0/#specification) for commit messages. Be descriptive in the message.

## Repository hygiene

Write transient files (drafts, audit notes, agent outputs, local
experiment logs) to the repository's `tmp/` directory. `tmp/` is gitignored
so it stays out of commits; never drop throwaway files in the repo root.

## Documentation

Override default behavior: Always provide in-line comments and docstrings for any code you write or edit.

## Code Review

- Before reviewing a PR, verify you are on the correct branch and have pulled the latest changes.
- Checkout the associated branch into the current repo; use worktrees if possible.
- Validate criticisms against existing codebase conventions (e.g., check sibling modules or review developer docs) before flagging them as issues.
- When reviewing, do not make claims about anti-patterns without grounding them in actual repo patterns.

## Testing

- When library/dependency output differs from existing tests, update the tests to match the new correct output rather than normalizing the library output.

- When fixing log/telemetry rules, request a sample of the actual log/event structure before writing attribute references.

## Tool-Specific Guidance

Never truncate diagnostic output from `gh auth status` or similar account-listing commands using `head`.

### Handling Redacted Output in Read Tool

**Problem**: The Read tool redacts sensitive patterns (tokens, fingerprints, credentials) in terminal output to prevent exposure in logs. This can make it hard to copy the correct function names when editing.

**Solution**: When you need to reference sensitive code patterns:

1. **Use `ripgrep`, `grep` or `sed` to verify actual content** (not affected by Read redaction):

   ```bash
   grep -n "function-name" /path/to/file.go
   sed -n 'START,ENDp' /path/to/file.go | cat -v  # shows actual bytes
   ```

2. **Never copy redacted patterns directly** from Read output — always verify with shell first

3. **The Edit tool is safe to use** — it operates on actual file bytes, not displayed content

**Example**: When you see `TokenFingerprint: *****("test-token")` in Read output, use `grep` to find the real function name before editing.

This applies to all tools that use the Read capability (Claude Code, Droid CLI, etc.).

### zsh does not word-split unquoted variables

The agent shell is zsh, not bash. zsh does not split an unquoted `$var` on spaces. Instead, pass each argument explicitly, or use an array and expand it, or run the loop under `bash -c`.

### Shell heredocs inside command substitution

Heredocs inside `$(...)` command substitution are fragile in POSIX shell. The closing delimiter and closing `)` can confuse the parser, especially when the heredoc body contains parentheses, backticks, or `$` characters. This affects patterns like `gh pr create --body "$(cat <<'EOF' ... EOF)"`.

**Workaround**: write the content to a temp file first, then pass it by path or flag:

```sh
gh pr create --body-file /tmp/pr-body.md
git commit -F /tmp/commit-msg.txt
```

For git commits specifically, `git commit -F - <<'EOF'` (stdin heredoc without command substitution) works reliably and avoids the issue entirely.

### GitHub PR descriptions

- PR descriptions use CRLF line endings, as GitHub's web editor saves them. Before `gh pr create`/`gh pr edit --body-file`, convert the body with `perl -pi -e 's/\r?\n/\r\n/' <file>`; this is safe to run twice.
- Before editing a PR description, re-fetch it with `gh pr view <n> --json body -q .body` and change only the sections that need it. Never overwrite the description from a local draft; the author may have edited it on GitHub.

## Output Formats

- BUGBOT.md and `.cursor/` rule files should be formatted as Cursor bugbot reference guides (machine-readable rule files), NOT human-readable checklists.

## MCP Guidance

### Atlassian MCP (JIRA / Confluence)

When using Atlassian MCP tools (JIRA, Confluence), always default to **standard Markdown syntax** and pass `contentFormat: "markdown"` (the default) if it is a valid parameter, unless otherwise specified.

## Technical decision docs (pros/cons, Confluence)

**Style**

- One clause per bullet. Cut hedges.
- Bold lead phrase + one supporting clause for flagged risks, not a paragraph.
- State shared rationale once; cross-reference it elsewhere instead of repeating.

**Sourcing**

- Re-read the actual Slack/doc message before paraphrasing it — don't infer.
- Surface unresolved sub-decisions (e.g. salt strategy) as open questions, don't quietly settle them.

**Confluence**

- Never break a line inside a table cell — breaks row parsing, mangles the table.
- Re-fetch the page immediately before every edit; people edit directly between calls.
- After reordering a numbered list, grep the doc for stale "see Item N" references.

**Process**

- Confirm doc structure/scope before drafting, not after.
- When the recommendation changes, audit every downstream section that assumed the old one.

## CodeGraph

- For call-flow, dependency, symbol-reference, and impact questions in repos that already have a `.codegraph/` index, prefer `codegraph_explore` (MCP) or the read-only CLI commands (`codegraph explore`, `query`, `node`, `files`, `callers`, `callees`, `impact`, `affected`) over broad filesystem searches.
- If `.codegraph/` is missing in a real project, run `gentle-ai codegraph init --cwd <project-root>` once without asking. Never initialize `$HOME`, temporary directories, or an enclosing repository in place of the explicit working-directory target.
- Before CLI intelligence reads, run `codegraph sync -q <project-root>`; an existing index is not proof of freshness.
- Agents run read-only commands plus `init` only. Lifecycle commands (`uninit`, `upgrade`, `index` rebuilds, `install`) are run by the user, never the agent.
- Every worktree gets its own `.codegraph/` index; never copy or symlink an index between checkouts.

## Worktree placement

- All git worktrees are created at `<repo>/.aj/workspaces/<repo-name>/<worktree-name>` (Orca's layout). This supersedes any guidance suggesting `<repo-parent>/<repo-name>-worktrees/` sibling directories; never place worktrees under `/tmp`.
