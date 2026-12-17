# Conditionally Including Work Content in Dotfiles

Runbook for keeping work-related dotfile content (internal hostnames,
work-only aliases, IT-mandated scripts) out of non-work machines and out of
the public repo where appropriate.

## The gate variable: `.work`

All work conditional logic keys off a single boolean, `data.work`, set during
`chezmoi init`:

```toml
# .chezmoi.toml.tmpl
{{ $isWorkMachine := promptBoolOnce . "hasDrDev" "Is this a work machine" }}
# ...
[data]
work = {{ $isWorkMachine }}
```

`hasDrDev` is the historical prompt key (kept stable so existing chezmoi
users are not re-prompted); the prompt text and the data field are now both
generic. On non-work machines, `work = false`. Every work-specific pattern
below checks this flag. Templates use `{{ .work }}` (or `{{ .isWorkMachine }}`
inside the config); there is no `.dr` alias.

Reference: [Configuration file / Template data](https://www.chezmoi.io/reference/configuration-file/),
[`promptBoolOnce`](https://www.chezmoi.io/reference/templates/functions/#promptboolonce)

---

## Pattern 1: `promptStringOnce` for internal hostnames

**Use when:** a template needs an internal hostname that should not appear
in the repo.

The hostname is prompted at `chezmoi init` time, stored in the local config
(`~/.config/chezmoi/chezmoi.toml`), and referenced in templates as a
variable. The repo contains only `{{ .hostname }}`, never the value.

### Setup

Add a `promptStringOnce` entry, gated on `.work` so non-work machines are
never prompted:

```toml
# .chezmoi.toml.tmpl
{{ $artifactoryHost := "" }}
{{- if $isWorkMachine }}
{{- $artifactoryHost = promptStringOnce . "artifactoryHost" "DataRobot Artifactory hostname" }}
{{- end }}

[data]
artifactoryHost = {{ $artifactoryHost | quote }}
```

### Usage in templates

```ini
# dot_pip/pip.conf.tmpl
[install]
{{- if .work }}
trusted-host = {{ .artifactoryHost }}
{{- end }}
index-url = https://pypi.org/simple
{{- if .work }}
extra-index-url =
        https://{{ .artifactoryHost }}/artifactory/api/pypi/python-all/simple
{{- end }}
```

On non-work machines: `artifactoryHost` is `""`, the `{{- if .work }}`
blocks are skipped, and the rendered file is a plain pip.conf with no work
references.

### Adding more hostnames

Extend the same pattern for each internal hostname:

```toml
{{- if $isWorkMachine }}
{{- $artifactoryHost = promptStringOnce . "artifactoryHost" "Artifactory hostname" }}
{{- $jenkinsHost    = promptStringOnce . "jenkinsHost" "Jenkins hostname" }}
{{- $internalGitHost = promptStringOnce . "internalGitHost" "Internal Git hostname" }}
{{- end }}
```

Then reference `{{ .jenkinsHost }}`, `{{ .internalGitHost }}`, etc. in any
template. Each resolves to `""` on non-work machines.

**Limitation:** gets tedious with many hostnames. For dozens of hostnames
or content more complex than simple substitution, consider encryption
(Pattern 4) or a separate work repo (Pattern 5).

Reference: [`promptStringOnce`](https://www.chezmoi.io/reference/templates/functions/#promptstringonce),
[Template data](https://www.chezmoi.io/user-guide/templating/#template-data)

---

## Pattern 2: `.chezmoiignore` for work-only files

**Use when:** an entire file should only exist on work machines (work-only
aliases, work-specific scripts you author).

### Setup

Create the file in the chezmoi source tree as normal. Then add a gate in
`.chezmoiignore` so it is skipped on non-work machines:

```
# .chezmoiignore
{{- if not .work }}
.shellrc.d/56-work-aliases.sh
.local/bin/work-only-script
{{- end }}
```

Patterns match **target paths** (e.g. `.shellrc.d/56-work-aliases.sh`, not
`dot_shellrc.d/56-work-aliases.sh`).

### Work-only aliases example

```sh
# dot_shellrc.d/56-work-aliases.sh
{{- if .work }}
alias jenkins="open https://{{ .jenkinsHost }}"
alias drdep="dr deployment"
{{- end }}
```

The file is sourced by both bash and zsh (via the `~/.shellrc.d/` loop in
`dot_bashrc.tmpl` and `dot_zshrc.tmpl`). On non-work machines, the file
either doesn't exist (ignored by chezmoi) or renders to an empty file.

### Combining with Pattern 1

If the file contains internal hostnames, use `promptStringOnce` (Pattern 1)
for the hostname values and `.chezmoiignore` (Pattern 2) to suppress the
file entirely on non-work machines. The two patterns compose cleanly.

Reference: [`.chezmoiignore`](https://www.chezmoi.io/reference/special-files/chezmoiignore/)

---

## Pattern 3: `.chezmoiexternal` for IT-mandated scripts

**Use when:** scripts are authored by IT/engineering, live in a central
repo, and need to stay in sync independently of your dotfiles.

`.chezmoiexternal` pulls files from external sources directly to the target
directory. The content never enters your dotfiles repo. Use a `.tmpl`
extension on the external config to gate it on `.work`.

### Setup

```toml
# .chezmoiexternal.toml.tmpl
{{- if .work }}
[".local/bin/company-vpn-check"]
    type = "file"
    url = "https://internal-git/it-scripts/raw/main/company-vpn-check"
    refreshPeriod = "24h"

[".local/bin/onboarding-verify"]
    type = "file"
    url = "https://internal-git/it-scripts/raw/main/onboarding-verify"
    refreshPeriod = "168h"
{{- end }}
```

On work machines, chezmoi pulls these files to `~/.local/bin/` and refreshes
them at the specified interval. On non-work machines, the `{{- if .work }}`
gate means the externals are not even declared.

Force a refresh with:

```sh
chezmoi --refresh-externals apply
```

### Limitations

- External files are **static** — no template processing. Cannot use
  `{{ .artifactoryHost }}` in them.
- `git-repo` type externals are managed by git, not chezmoi; their contents
  won't appear in `chezmoi diff` or `chezmoi dump`.
- For large archives, use a `run_onchange_` script instead (see warning in
  the chezmoi docs).

Reference: [Include files from elsewhere](https://www.chezmoi.io/user-guide/include-files-from-elsewhere/),
[`.chezmoiexternal` format](https://www.chezmoi.io/reference/special-files/chezmoiexternal-format/)

---

## Pattern 4: age encryption (for future, more sensitive content)

**Use when:** work content is more sensitive than just hostnames — internal
tool names, infrastructure topology, API patterns — and you want it
cryptographically hidden in the repo while keeping a single repo.

### Setup

1. Generate an age key:

   ```sh
   chezmoi age-keygen --output="$HOME/key.txt"
   ```

2. Add encryption config to `.chezmoi.toml.tmpl`:

   ```toml
   encryption = "age"
   [age]
       identity = "{{ .chezmoi.homeDir }}/key.txt"
       recipient = "age1..."  # your public key from step 1
   ```

   `encryption` must be at the top level, before any `[section]`.

3. Add a file with encryption:

   ```sh
   chezmoi add --encrypt ~/.some-work-config
   ```

   The file is stored in the repo as `encrypted_...` (ASCII-armored
   ciphertext). `chezmoi edit` transparently decrypts before editing and
   re-encrypts on save.

### Key management

- The key file (`key.txt`) lives locally, never in the repo.
- Distribute it to work machines out-of-band (1Password, AirDrop, etc.).
- Losing the key means losing the ability to decrypt. Back it up.

### The dual-file pattern

You cannot have two source files mapping to the same target. To have a
plain file on non-work machines and an encrypted work version, use
`.chezmoiignore` to ensure only one is active per machine:

```
# .chezmoiignore
{{- if .work }}.pip/pip.conf{{- end }}        # ignore plain on work machines
{{- if not .work }}.pip/pip.conf{{- end }}    # ignore encrypted on non-work
```

- `dot_pip/pip.conf` — plain static file, basic config, no work content.
- `encrypted_dot_pip/pip.conf.tmpl` — encrypted, full work template.

Since `.chezmoiignore` removes one before the other is active, there is no
target conflict.

### When to use this over Patterns 1-2

- Content contains more than hostname substitution (embedded secrets,
  internal tool names, infrastructure details).
- You want the URL *paths* or alias *contents* hidden, not just the
  hostnames.
- You have a large volume of sensitive work content that makes
  `promptStringOnce` impractical.

Reference: [age encryption](https://www.chezmoi.io/user-guide/encryption/age/),
[Encryption overview](https://www.chezmoi.io/user-guide/encryption/)

---

## Pattern 5: Separate work repo (for future, large-scale separation)

**Use when:** you want complete repo-level separation — zero work content
in the public repo, not even encrypted ciphertext.

Chezmoi does not natively support multiple `sourceDir` values. Two
sub-approaches:

### 5a: Two chezmoi invocations

Keep the main repo for personal dotfiles. Create a private work repo in
chezmoi format. On work machines, run both:

```sh
chezmoi apply                              # personal dotfiles
chezmoi --source="$HOME/work-dotfiles" apply  # work dotfiles
```

The work repo contains only work-specific files. Both apply to the same
target, so the work repo's files overwrite the personal repo's for the same
targets. Coordinate which files each repo manages to avoid conflicts.

### 5b: `.chezmoiexternal` with `type = "git-repo"`

Pull a private work repo into a target subdirectory:

```toml
# .chezmoiexternal.toml.tmpl
{{- if .work }}
[".local/share/work-tools"]
    type = "git-repo"
    url = "https://internal-git/work-dotfiles.git"
    refreshPeriod = "24h"
{{- end }}
```

Limitation: `git-repo` externals are managed by git, not chezmoi. Files
inside are not interpreted as chezmoi templates. Good for static scripts,
not for templated configs.

Reference: [Include files from elsewhere](https://www.chezmoi.io/user-guide/include-files-from-elsewhere/),
[Configuration file / `sourceDir`](https://www.chezmoi.io/reference/configuration-file/)

---

## Decision matrix

| Content type                     | Sensitive part      | Pattern |
|----------------------------------|---------------------|---------|
| pip.conf with artifactory        | Hostname            | 1 (promptStringOnce) — already in place |
| Work-only aliases with hostnames | Hostname            | 1 + 2 (promptStringOnce + .chezmoiignore) |
| Work-only aliases (no hostnames) | None (just gate)    | 2 (.chezmoiignore) |
| IT-mandated scripts              | N/A (external)      | 3 (.chezmoiexternal) |
| Complex work configs with secrets | Content itself    | 4 (age encryption) |
| Large volume of work dotfiles    | Everything          | 5 (separate work repo) |

## Current state

As of this writing, the repo uses:

- **Pattern 1** for `artifactoryHost` in `dot_pip/pip.conf.tmpl` and
  `dot_Rprofile.tmpl`.
- **Pattern 2** in `.chezmoiignore` for `workspace/DataRobot` and
  `.claude/skills/tech-debt-epic`.
- **Pattern 4** (age encryption) for `tech-debt-epic/references/` —
  `worked-example.md` and `jira-fields.md` are stored as
  `dot_claude/skills/tech-debt-epic/references/encrypted_*.md`
  (ciphertext). The per-file `encrypted_` attribute decrypts them onto
  `~/.claude/skills/tech-debt-epic/references/` — the previous
  `encrypted_dot_claude/` layout applied the prefix to a *directory*,
  which chezmoi deploys literally as `~/encrypted_dot_claude/` raw
  ciphertext. The `.chezmoiignore` gate (Pattern 2) ensures non-work
  machines never attempt decryption.
- **Pattern 2** plus 1Password (no encryption) for firefighter-cli; see the
  "firefighter-cli" section below.
- `{{- if .work }}` conditionals in `dot_zshrc.tmpl` for work shell setup
  (quantumrc, GPG, env script).

Patterns 3 and 5 are documented for future use but not yet implemented.

## gentle-ai coexistence: seed-then-ignore

[gentle-ai](https://github.com/Gentleman-Programming/gentle-ai) rewrites
a fixed, hardcoded set of agent config files — including
`~/.claude/CLAUDE.md` and `~/.config/opencode/AGENTS.md` — injecting its
own `<!-- gentle-ai:* -->` marker sections while preserving surrounding
content verbatim. When chezmoi also manages those targets, the two tools
fight: `chezmoi apply` clobbers the injected sections, and every
`gentle-ai sync` re-drifts the file from the chezmoi source.

Resolution, using the same gate-flag mechanism as `gimps`:

1. `gentleAi` is prompted at `chezmoi init` and stored in config `[data]`.
2. The repo keeps seed versions of the contested files:
   `dot_claude/CLAUDE.md` (slim stub importing `@~/.agents/AGENTS.md`)
   and `private_dot_config/opencode/AGENTS.md` (copy of the canonical
   personal rules). Machines without gentle-ai (`gentleAi = false`, the
   hasKey-guarded default) get them deployed and managed normally.
3. On gentle-ai machines (`gentleAi = true`), `.chezmoiignore` ignores
   both targets, so chezmoi never clobbers the injected sections and
   `chezmoi status` stays quiet. Seed them once manually, then hand them
   to gentle-ai:

   ```sh
   cd ~/.local/share/chezmoi
   cp dot_claude/CLAUDE.md ~/.claude/CLAUDE.md
   cp private_dot_config/opencode/AGENTS.md ~/.config/opencode/AGENTS.md
   gentle-ai sync
   ```

4. `gentle-ai sync` is the only writer of those files from then on.

Never symlink these targets to `~/.agents/AGENTS.md` instead: gentle-ai's
atomic writer fails closed on symlink targets (it refuses to read or
write through symlinks), which breaks `gentle-ai install`/`sync`.

## firefighter-cli (work machines)

[datarobot/firefighter-cli](https://github.com/datarobot/firefighter-cli) is the
on-call tool for the Buzok / GenAI SLA pages and the Notebooks (NBX) monitors. It
replaces ffwatch in the daily routine. Everything below is gated on `.work`
(Pattern 2) and uses no encryption: the tokens live in 1Password, never in this
repo.

| Piece | Source | Target |
|---|---|---|
| Credentials and settings | `workspace/firefighter-cli/dot_envrc` | `~/workspace/firefighter-cli/.envrc` |
| Permission gate for watch sessions | `workspace/firefighter-cli/dot_claude/settings.local.json` | `~/workspace/firefighter-cli/.claude/settings.local.json` |
| `firefight`, `ffw`, `ffui` functions | `dot_shellrc.d/57-firefighter.sh` | `~/.shellrc.d/57-firefighter.sh` |
| Clone, pin, `uv sync`, `direnv allow` | `run_onchange_after_firefighter-cli.sh.tmpl` | (script) |

**1Password items.** Account `datarobot.1password.com`, vault `Employee` (a
private vault), item type API Credential, secret in the `credential` field. The
titles all start with `alife ffwatch - ` so they are easy to search:

- `alife ffwatch - Harness PAT`
- `alife ffwatch - PagerDuty API Token` (a *user* token, so acks are attributed to you)
- `alife ffwatch - Chronosphere API Token` (expires in about 30 days)

The `.envrc` reads them with `op read` and pins `OP_ACCOUNT`, since a personal
account is also signed in. If `op` is locked, the variables stay unset and
`firefight doctor` names the missing credential.

**Pin.** The tool holds PagerDuty and Harness write tokens and `main` changes
daily, so the clone is checked out at one reviewed commit (`pin` in the run
script). To move it: read the upstream diff, change `pin`, `chezmoi apply`. The
current pin is the head of firefighter-cli PR #14 (`FIREFIGHTER_MODEL`); re-pin to
the merge commit once it lands.

**Watch sessions can write, so they are gated.** `task watch` starts Claude with
`--permission-mode auto`. The upstream "do not re-run or ack" rule is only a
prompt, so `settings.local.json` adds `permissions.ask` rules (honoured in auto
mode; the prompt goes to the phone through Remote Control) for `firefight rerun`,
`ack`, `resolve` and `note`, and for the Slack and Atlassian MCP write tools.

**Daily routine.**

- Morning: `good-morning` (runs `firefight doctor` and names whichever token
  expired), then `firefight status`.
- During the shift: `ffw` in a dedicated terminal tab. It holds off-shift pages
  and starts a phone-readable Claude session on a page, an NBX service alert, a
  burst of session pods, or PagerDuty going silent. Close the session to re-arm.
- At the desk: `ffui`. On a page: `firefight pages`, then `firefight triage <n>`;
  read the evidence lines before trusting the verdict.
- Week one on Buzok / GenAI pipelines is triage-only: read their runbooks (pane 3
  of `ffui`) before approving any re-run.
- Weekly: the rotation filter resets Monday 00:00; mint a new Chronosphere token
  before the old one expires.

## Encryption setup log

The age encryption (Pattern 4) was set up as follows:

1. **Install tools:** `brew install age git-filter-repo`
2. **Generate age key:** `chezmoi age-keygen --output=~/.config/chezmoi/age-key.txt`
3. **Add encryption config** to `.chezmoi.toml.tmpl`, gated on `.work`:
   ```toml
   {{- if $isWorkMachine }}
   encryption = "age"
   [age]
       identity = "{{ .chezmoi.homeDir }}/.config/chezmoi/age-key.txt"
       recipient = "age1..."
   {{- end }}
   ```
4. **Encrypt files** using the `age` CLI (chezmoi's `age encrypt` requires
   the config to be active, which it isn't on non-work machines):
   ```sh
   age -r <recipient> -a -o encrypted_dot_claude/.../file.md dot_claude/.../file.md
   ```
5. **Remove plaintext** source files (`git rm`).
6. **Commit** the encrypted versions and config changes.
7. **Purge history** with `git filter-repo`:
   ```sh
   git filter-repo --force --invert-paths \
     --path dot_claude/skills/tech-debt-epic/references/worked-example.md \
     --path dot_claude/skills/tech-debt-epic/references/jira-fields.md
   ```
   This rewrites all commits across all branches, changing every commit
   hash. `git filter-repo` removes the `origin` remote; re-add it with
   `git remote add origin <url>`.
8. **Force-push** all branches. If `main` has branch protection rules
   (non-fast-forward, pull-request required), temporarily disable the
   ruleset on GitHub, force-push, then re-enable.

### Key distribution

The age key at `~/.config/chezmoi/age-key.txt` must be distributed to each
work machine. It is not in the repo and cannot be recovered if lost. Back
it up somewhere safe (1Password, etc.).

On a new work machine, after `chezmoi init` (which prompts for `hasDrDev`
and configures encryption), copy the key file to
`~/.config/chezmoi/age-key.txt` and run `chezmoi apply`.
