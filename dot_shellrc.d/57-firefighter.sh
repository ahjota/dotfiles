# shellcheck shell=sh
# 57-firefighter.sh — shell entry points for firefighter-cli (work machines).
# Sourced by bash and zsh via the ~/.shellrc.d/ loops, so no shebang applies.
# Gated to work machines in .chezmoiignore (docs/work-dotfiles.md Pattern 2).
#
# firefighter-cli only runs from its clone (its config.yaml and log path
# resolve relative to the repo), and its credentials come from the clone's
# .envrc (1Password). These functions therefore run every command inside the
# clone with that environment loaded, so they work from any directory.

_FF_DIR="${HOME}/workspace/firefighter-cli"

# _ff_run CMD [ARG...]: run CMD in the clone with its direnv environment.
# `direnv exec` loads the .envrc but does not change directory, hence the cd.
# A subshell keeps the caller's working directory untouched.
_ff_run() {
	(cd "$_FF_DIR" && direnv exec . "$@")
}

# firefight ARGS...: the firefight CLI (status, pages, triage, doctor, ...).
firefight() { _ff_run uv run firefight "$@"; }

# ffw [ARGS...]: sleep until something pages, then hand off to a Claude session
# (`task watch`). Extra arguments go to `firefight watch`, e.g. `ffw --any-time`.
ffw() { _ff_run task watch -- "$@"; }

# ffui: the live dashboard (`task ui`).
ffui() { _ff_run task ui; }
