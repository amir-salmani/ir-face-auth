#!/usr/bin/env bash
# Install the rbw integration: the self-check helper, its single sudoers rule,
# and the face-first pinentry. Does not change rbw's config; that is one
# user-level command printed at the end, and undone the same way.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
[[ $EUID -eq 0 ]] || { echo "run with sudo" >&2; exit 1; }
[[ -x /usr/local/bin/irfa-pam-verify ]] || { echo "run packaging/install.sh first" >&2; exit 1; }
USERNAME="${1:-${SUDO_USER:-}}"
[[ -n "$USERNAME" && "$USERNAME" != root ]] || { echo "usage: install.sh <user>" >&2; exit 1; }

install -o root -g root -m 0755 "$REPO/packaging/irfa-verify-self" /usr/local/bin/irfa-verify-self
install -o root -g root -m 0755 "$REPO/integrations/rbw/pinentry-irfa" /usr/local/bin/pinentry-irfa
install -o root -g root -m 0755 "$REPO/integrations/rbw/irfa-rbw-store" /usr/local/bin/irfa-rbw-store

# Exactly one command, no arguments (the trailing "" forbids any).
tmp="$(mktemp)"
printf '%s ALL=(root) NOPASSWD: /usr/local/bin/irfa-verify-self ""\n' "$USERNAME" > "$tmp"
visudo -cqf "$tmp" || { rm -f "$tmp"; echo "sudoers rule failed validation" >&2; exit 1; }
install -o root -g root -m 0440 "$tmp" /etc/sudoers.d/irfa-verify-self
rm -f "$tmp"
visudo -cq || { rm -f /etc/sudoers.d/irfa-verify-self; echo "sudoers broke; rule removed" >&2; exit 1; }

echo "installed. As $USERNAME:"
echo "  irfa-rbw-store                         # once"
echo "  rbw config set pinentry pinentry-irfa  # undo: rbw config set pinentry pinentry-gnome3"
