#!/usr/bin/env bash
# Download, verify, and install the xclibc release libc cache.
set -euo pipefail

REPO=ef4tless/xclibc
TAG=v1.9.0
ARCH=all
DEST=${XCLIBC_HOME:-$HOME/glibc-all-in-one}

usage() {
    cat <<'EOF'
Usage: scripts/install-libs.sh [OPTIONS]

Options:
  --arch <all|amd64|i386>  cache architecture to install (default: all)
  --dest <dir>             glibc-all-in-one directory
                           (default: ~/glibc-all-in-one)
  --release <tag>          release tag (default: v1.9.0)
  -h, --help               show this help

Existing files with the same paths are replaced. Back up customized caches first.
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --arch)
            [ "$#" -ge 2 ] || { printf '%s\n' '--arch requires a value' >&2; exit 2; }
            ARCH=$2
            shift 2
            ;;
        --dest)
            [ "$#" -ge 2 ] || { printf '%s\n' '--dest requires a value' >&2; exit 2; }
            DEST=$2
            shift 2
            ;;
        --release)
            [ "$#" -ge 2 ] || { printf '%s\n' '--release requires a value' >&2; exit 2; }
            TAG=$2
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            printf 'Unknown option: %s\n' "$1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

case "$ARCH" in
    all) ARCHES=(amd64 i386) ;;
    amd64|i386) ARCHES=("$ARCH") ;;
    *) printf 'Unsupported architecture: %s\n' "$ARCH" >&2; exit 2 ;;
esac

case "$TAG" in
    v*.*.*) ;;
    *) printf 'Invalid release tag: %s\n' "$TAG" >&2; exit 2 ;;
esac

for command_name in tar zstd sha256sum mktemp; do
    command -v "$command_name" >/dev/null 2>&1 || {
        printf 'Missing required command: %s\n' "$command_name" >&2
        exit 1
    }
done

if command -v curl >/dev/null 2>&1; then
    DOWNLOADER=curl
elif command -v wget >/dev/null 2>&1; then
    DOWNLOADER=wget
else
    printf '%s\n' 'Either curl or wget is required.' >&2
    exit 1
fi

BASE_URL=${XCLIBC_RELEASE_BASE_URL:-https://github.com/$REPO/releases/download/$TAG}
BASE_URL=${BASE_URL%/}

download() {
    local url=$1
    local output=$2
    if [ "$DOWNLOADER" = curl ]; then
        curl --fail --location --retry 3 --output "$output" "$url"
    else
        wget -O "$output" "$url"
    fi
}

mkdir -p "$DEST"
WORK_DIR=$(mktemp -d "$DEST/.xclibc-install.XXXXXX")
trap 'rm -rf -- "$WORK_DIR"' EXIT

for current_arch in "${ARCHES[@]}"; do
    asset="xclibc-libs-$TAG-$current_arch.tar.zst"
    checksum="$asset.sha256"
    extract_dir="$WORK_DIR/extract-$current_arch"

    printf '[*] Downloading %s\n' "$asset"
    download "$BASE_URL/$asset" "$WORK_DIR/$asset"
    download "$BASE_URL/$checksum" "$WORK_DIR/$checksum"

    printf '[*] Verifying SHA-256\n'
    (cd "$WORK_DIR" && sha256sum --check "$checksum")

    # Extract into a new empty directory before merging into the user cache.
    mkdir "$extract_dir"
    printf '[*] Extracting %s cache\n' "$current_arch"
    tar -I 'zstd -d -T0' -xf "$WORK_DIR/$asset" -C "$extract_dir"
    [ -d "$extract_dir/libs" ] || {
        printf '%s\n' "Archive does not contain a libs directory: $asset" >&2
        exit 1
    }

    mkdir -p "$DEST/libs"
    cp -a "$extract_dir/libs/." "$DEST/libs/"
    rm -rf -- "$extract_dir"
    rm -f -- "$WORK_DIR/$asset" "$WORK_DIR/$checksum"
    printf '[+] Installed %s cache into %s\n' "$current_arch" "$DEST/libs"
done

printf '[+] libc cache installation complete\n'
