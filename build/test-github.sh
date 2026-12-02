#!/usr/bin/env bash
# Checks the published nOS packages: downloads them from the GitHub release with signatures required,
# the way an installed nOS does, then checks that a changed database is refused. Run as root in nos-build.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$here/build/release.conf"
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir -p "$t/db" "$t/cache" "$t/gnupg"
pacman-key --gpgdir "$t/gnupg" --init >/dev/null 2>&1
bsdtar -xOf /var/lib/nos/repo/nos-keyring-*.pkg.tar.zst usr/share/pacman/keyrings/nos.gpg > "$t/nos.gpg"
pacman-key --gpgdir "$t/gnupg" --add "$t/nos.gpg" >/dev/null 2>&1
fpr=$(gpg --with-colons --show-keys "$t/nos.gpg" | awk -F: '/^fpr/{print $10; exit}')
pacman-key --gpgdir "$t/gnupg" --lsign-key "$fpr" >/dev/null 2>&1
printf '[options]\nArchitecture = auto\n[nos]\nSigLevel = Required\nServer = https://github.com/%s/releases/latest/download\n' "$GITHUB_REPO" > "$t/pacman.conf"
p() { pacman --config "$t/pacman.conf" --dbpath "$t/db" --cachedir "$t/cache" --gpgdir "$t/gnupg" --noconfirm "$@"; }
p -Sy
echo "Packages: $(p -Sl nos | wc -l)"
p -Swdd nos-clock | tail -2
echo "--- changed database:"
echo junk >> "$t/db/sync/nos.db"
if p -Swdd nos-clock >/dev/null 2>&1; then echo "ACCEPTED (bad)"; exit 1; else echo "refused (good)"; fi
