#!/usr/bin/env bash
# Puts the packages of the last build on GitHub as a new release. Installed nOS finds them there.
# Run as root in nos-build after build-iso.sh, once "gh auth login" was done (see GITHUB.md).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$here/build/release.conf"
[[ -n "${GITHUB_REPO:-}" ]] || { echo "Set GITHUB_REPO in build/release.conf first." >&2; exit 1; }
command -v gh >/dev/null || { echo "gh is missing: pacman -S github-cli" >&2; exit 1; }
repo=/var/lib/nos/repo
[[ -f $repo/nos.db.sig ]] || { echo "No signed build in $repo. Run build-iso.sh first." >&2; exit 1; }
out=/var/lib/nos/release; rm -rf "$out"; mkdir -p "$out"
# GitHub keeps files, not links, and pacman asks for nos.db and nos.files by those names.
for f in "$repo"/*; do cp -L "$f" "$out/$(basename "$f")"; done
rm -f "$out"/*.old "$out"/*.old.sig
tag="v$(cat "$repo/stamp")"
gh release view "$tag" --repo "$GITHUB_REPO" >/dev/null 2>&1 && { echo "$tag is already published." >&2; exit 1; }
notes="nOS packages built $(date -u -d "@$(stat -c %Y "$repo/stamp")" '+%Y-%m-%d %H:%M UTC'). Installed nOS takes these through nOS Smart Update."
gh release create "$tag" --repo "$GITHUB_REPO" --title "nOS $tag" --notes "$notes" "$out"/*
echo "Published $tag: $(ls "$out" | wc -l) files."
