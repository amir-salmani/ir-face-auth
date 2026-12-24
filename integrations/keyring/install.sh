#!/usr/bin/env bash
# Install the keyring integration. Seal the password afterwards with
#   sudo irfa-keyring-store
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
[[ $EUID -eq 0 ]] || { echo "run with sudo" >&2; exit 1; }
USERNAME="${1:-${SUDO_USER:-}}"
[[ -n "$USERNAME" && "$USERNAME" != root ]] || { echo "usage: install.sh <user>" >&2; exit 1; }
D="$REPO/integrations/keyring"
install -o root -g root -m 0755 "$D/irfa-keyring-release" /usr/local/bin/irfa-keyring-release
install -o root -g root -m 0755 "$D/irfa-keyring-store"   /usr/local/bin/irfa-keyring-store
install -o root -g root -m 0755 "$D/irfa-keyring-unlock"  /usr/local/bin/irfa-keyring-unlock
install -o root -g root -m 0755 "$D/irfa-keyring-feed"    /usr/local/bin/irfa-keyring-feed
install -o root -g root -m 0644 "$D/irfa-keyring-unlock.service" /usr/lib/systemd/user/irfa-keyring-unlock.service
tmp="$(mktemp)"
printf '%s ALL=(root) NOPASSWD: /usr/local/bin/irfa-keyring-release ""\n' "$USERNAME" > "$tmp"
visudo -cqf "$tmp" || { rm -f "$tmp"; echo "sudoers rule failed validation" >&2; exit 1; }
install -o root -g root -m 0440 "$tmp" /etc/sudoers.d/irfa-keyring-release
rm -f "$tmp"
visudo -cq || { rm -f /etc/sudoers.d/irfa-keyring-release; echo "sudoers broke; rule removed" >&2; exit 1; }
echo "installed. As $USERNAME: sudo irfa-keyring-store ; systemctl --user enable irfa-keyring-unlock.service"
