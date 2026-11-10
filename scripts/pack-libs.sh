#!/usr/bin/env bash
# Build architecture-specific release archives from a glibc-all-in-one cache.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: scripts/pack-libs.sh <release-tag> <libs-dir> <empty-output-dir>

Example:
  scripts/pack-libs.sh v1.9.0 ~/glibc-all-in-one/libs ./dist

The output directory must be new or empty. Existing files are never overwritten.
EOF
}

if [ "${1:-}" = -h ] || [ "${1:-}" = --help ]; then
    usage
    exit 0
fi
[ "$#" -eq 3 ] || { usage >&2; exit 2; }

TAG=$1
LIBS_DIR=${2%/}
OUT_DIR=${3%/}

case "$TAG" in
    v*.*.*) ;;
    *) printf 'Invalid release tag: %s\n' "$TAG" >&2; exit 2 ;;
esac
[ -d "$LIBS_DIR" ] || { printf 'Not a directory: %s\n' "$LIBS_DIR" >&2; exit 1; }
for command_name in tar zstd sha256sum; do
    command -v "$command_name" >/dev/null 2>&1 || {
        printf 'Missing required command: %s\n' "$command_name" >&2
        exit 1
    }
done

mkdir -p "$OUT_DIR"
if find "$OUT_DIR" -mindepth 1 -print -quit | grep -q .; then
    printf 'Output directory must be empty: %s\n' "$OUT_DIR" >&2
    exit 1
fi

CACHE_ROOT=$(dirname "$LIBS_DIR")
LIBS_BASE=$(basename "$LIBS_DIR")
MANIFEST="$OUT_DIR/xclibc-libs-$TAG-manifest.tsv"
printf 'version\tarchitecture\tasset\n' > "$MANIFEST"

for current_arch in amd64 i386; do
    asset="xclibc-libs-$TAG-$current_arch.tar.zst"
    entries=()
    versions=()

    while IFS= read -r name; do
        entries+=("$LIBS_BASE/$name")
        versions+=("$name")
    done < <(find "$LIBS_DIR" -mindepth 1 -maxdepth 1 -type d \
        -name "*_$current_arch" -printf '%f\n' | sort -V)

    [ "${#entries[@]}" -gt 0 ] || {
        printf 'No %s versions found in %s\n' "$current_arch" "$LIBS_DIR" >&2
        exit 1
    }

    for version_name in "${versions[@]}"; do
        printf '%s\t%s\t%s\n' "$version_name" "$current_arch" "$asset" >> "$MANIFEST"
    done

    printf '[*] Packing %d %s versions into %s\n' \
        "${#entries[@]}" "$current_arch" "$asset"
    tar --sort=name --owner=0 --group=0 --numeric-owner \
        -I 'zstd -T0 -6' -cf "$OUT_DIR/$asset" \
        -C "$CACHE_ROOT" "${entries[@]}"

    zstd -t "$OUT_DIR/$asset"
    (cd "$OUT_DIR" && sha256sum "$asset" > "$asset.sha256")
done

printf '[+] Release assets written to %s\n' "$OUT_DIR"
