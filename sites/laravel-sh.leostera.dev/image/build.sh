#!/usr/bin/env bash
# Builds dist/laravel-sh.erofs.bin, the root file system the Durable Object
# boots: Alpine's aarch64 minirootfs, the packages Laravel Bash needs, this
# repository's app with its database migrated and seeded and its views
# compiled, and rootfs/ (the init). It is an erofs image labelled kwroot,
# which unkernel's base initramfs mounts read-only under a tmpfs overlay.
#
# Runs in an arm64 Alpine container (Docker or OrbStack), the same Alpine
# and architecture as the guest, so the app is prepared with the binaries
# that will run it. --privileged lets it mount /proc and /dev in the chroot.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$here" rev-parse --show-toplevel)
out="$here/../dist"
mkdir -p "$out"

app=$(mktemp -d)
trap 'rm -rf "$app"' EXIT
# The app as committed or staged in this checkout, without the sites.
git -C "$repo" ls-files -z -- . ':!:sites' ':!:.gitmodules' | (cd "$repo" && tar --null -T - -cf -) | tar -xf - -C "$app"

docker run --rm --privileged --platform linux/arm64 -e COMPRESS \
  -v "$app:/app:ro" -v "$here:/image:ro" -v "$out:/out" \
  alpine:3.24 sh /image/inside.sh
ls -l "$out/laravel-sh.erofs.bin"
