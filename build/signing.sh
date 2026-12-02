#!/usr/bin/env bash
# The key that signs nOS's packages. Made once, kept in /var/lib/nos/signing, with a copy in D:\nOS\keys.
# Writes the public half into packages/nos-keyring, along with where installed nOS finds new packages.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GNUPGHOME=/var/lib/nos/signing
copy="$here/keys/nos-signing-secret.asc"
if [[ ! -d $GNUPGHOME ]]; then
  install -d -m700 "$GNUPGHOME"
  if [[ -f $copy ]]; then gpg --batch --quiet --import "$copy"
  else
    gpg --batch --quiet --passphrase '' --quick-gen-key "nOS packages <packages@nos.invalid>" ed25519 sign never
    gpg --batch --armor --export-secret-keys > "$copy"
  fi
fi
[[ -f $copy ]] || gpg --batch --armor --export-secret-keys > "$copy"
fpr="$(gpg --batch --with-colons --list-secret-keys | awk -F: '/^fpr/ {print $10; exit}')"
k="$here/packages/nos-keyring"
gpg --batch --armor --export "$fpr" > "$k/nos.gpg"
echo "$fpr:4:" > "$k/nos-trusted"
source "$here/build/release.conf"
{
  echo "# Where nOS's own packages come from. Written by the build (build/release.conf)."
  [[ -n "${GITHUB_REPO:-}" ]] && echo "Server = https://github.com/$GITHUB_REPO/releases/latest/download"
  echo "Server = file:///var/lib/nos/repo"
} > "$k/nos-mirrorlist"
# The build machine installs these too (tests, and the image itself), so it must know the key.
if ! pacman-key --list-keys "$fpr" >/dev/null 2>&1; then
  pacman-key --add "$k/nos.gpg" >/dev/null 2>&1 && pacman-key --lsign-key "$fpr" >/dev/null 2>&1
fi
echo "$fpr"
