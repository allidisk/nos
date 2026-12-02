#!/usr/bin/env bash
# Builds packages/* into a local pacman repo used only while building the image.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root." >&2; exit 1; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo=/var/lib/nos/repo
src=/var/lib/nos/pkgbuild

stamp="$(date -u +%Y%m%d%H%M)"
bash "$here/signing.sh" >/dev/null
id builder &>/dev/null || useradd --system --create-home --home-dir /var/lib/nos/builder --shell /usr/bin/bash builder
rm -rf --one-file-system "$repo" "$src"
install -d -o builder -g builder "$repo" "$src"

for dir in "$here"/../packages/*/; do
  [[ -f "$dir/PKGBUILD" ]] || continue
  name="$(basename "$dir")"
  cp -r "$dir" "$src/$name"
  # A build number, so that an installed nOS sees a newer image as newer.
  sed -i "s/^pkgrel=.*/pkgrel=$stamp/" "$src/$name/PKGBUILD"
  find "$src/$name" -type f -exec chmod 644 {} +
  chown -R builder:builder "$src/$name"
  (cd "$src/$name" && runuser -u builder -- env PKGDEST="$repo" PACKAGER="nOS project <packages@nos.invalid>" makepkg --force --nodeps --noconfirm)
  rm -f /var/cache/pacman/pkg/"$name"-*   # never reuse an older build of the same version
done
# Signed, so that installed nOS can take them from the internet.
export GNUPGHOME=/var/lib/nos/signing
for p in "$repo"/*.pkg.tar.zst; do gpg --batch --yes --detach-sign --no-armor "$p"; done
repo-add -q --sign "$repo/nos.db.tar.gz" "$repo"/*.pkg.tar.zst
echo "$stamp" > "$repo/stamp"
