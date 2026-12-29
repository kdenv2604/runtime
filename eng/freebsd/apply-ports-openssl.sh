#!/bin/sh
set -eu

case "$(uname -s):$(uname -m)" in
    FreeBSD:amd64|FreeBSD:arm64|FreeBSD:aarch64) ;;
    *) printf 'This overlay is for the FreeBSD amd64 and ARM64 builds.\n' >&2; exit 1 ;;
esac
script_dir=$(CDPATH= cd "$(dirname "$0")" && pwd -P)
repo=$(git -C "$script_dir" rev-parse --show-toplevel)
set -- "$script_dir/ports/base-openssl.patch" "$script_dir/ports/openssl-shim.patch"
git -C "$repo" apply --check -p2 "$@"
# У патчей Ports пути начинаются с src/runtime/. В форке этот компонент в корне.
git -C "$repo" apply -p2 "$@"
