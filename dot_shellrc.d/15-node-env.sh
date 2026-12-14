# shellcheck shell=sh
# 15-node-env.sh — n (node version manager) install prefix.
# Sourced by bash and zsh via the ~/.shellrc.d/ loops.

# n defaults N_PREFIX to /usr/local, which needs root on Linux. Redirect
# to ~/.local instead — its bin dir is already prepended to PATH by the
# shell rc files, so `n <version>` puts node/npm/npx on PATH without
# sudo. macOS machines keep n's default prefix, so this is Linux-only.
# The :- guard lets a machine override it earlier (e.g. ~/.profile).
if [ "$(uname -s)" = "Linux" ]; then
    export N_PREFIX="${N_PREFIX:-$HOME/.local}"
fi
