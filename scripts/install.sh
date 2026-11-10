#!/usr/bin/env bash
# Install xclibc and its Claude Code skill without modifying system directories.
set -euo pipefail

ROOT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
BIN_DIR=${XCLIBC_BIN_DIR:-$HOME/.local/bin}
SKILL_ROOT=${XCLIBC_SKILL_ROOT:-$HOME/.claude/skills}
LIBC_HOME=${XCLIBC_HOME:-$HOME/glibc-all-in-one}
WITH_LIBS=0
ARCH=all

usage() {
    cat <<'EOF'
Usage: scripts/install.sh [OPTIONS]

Options:
  --with-libs          also download and install the release libc cache
  --arch <all|amd64|i386>
                       cache architecture to install (default: all)
  --bin-dir <dir>      executable directory (default: ~/.local/bin)
  --skill-root <dir>   Claude skills directory (default: ~/.claude/skills)
  --libc-home <dir>    glibc-all-in-one directory (default: ~/glibc-all-in-one)
  -h, --help           show this help
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --with-libs)
            WITH_LIBS=1
            shift
            ;;
        --arch)
            [ "$#" -ge 2 ] || { printf '%s\n' '--arch requires a value' >&2; exit 2; }
            ARCH=$2
            shift 2
            ;;
        --bin-dir)
            [ "$#" -ge 2 ] || { printf '%s\n' '--bin-dir requires a value' >&2; exit 2; }
            BIN_DIR=$2
            shift 2
            ;;
        --skill-root)
            [ "$#" -ge 2 ] || { printf '%s\n' '--skill-root requires a value' >&2; exit 2; }
            SKILL_ROOT=$2
            shift 2
            ;;
        --libc-home)
            [ "$#" -ge 2 ] || { printf '%s\n' '--libc-home requires a value' >&2; exit 2; }
            LIBC_HOME=$2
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
    all|amd64|i386) ;;
    *) printf 'Unsupported architecture: %s\n' "$ARCH" >&2; exit 2 ;;
esac

SKILL_DIR="$SKILL_ROOT/xclibc-pwn-env"
mkdir -p "$BIN_DIR" "$SKILL_DIR/scripts"
install -m 0755 "$ROOT_DIR/xclibc" "$BIN_DIR/xclibc"
install -m 0644 "$ROOT_DIR/skills/xclibc-pwn-env/SKILL.md" "$SKILL_DIR/SKILL.md"
install -m 0755 "$ROOT_DIR/skills/xclibc-pwn-env/scripts/pwn_env_probe.sh" \
    "$SKILL_DIR/scripts/pwn_env_probe.sh"

printf '[+] xclibc installed to %s\n' "$BIN_DIR/xclibc"
printf '[+] Claude Code skill installed to %s\n' "$SKILL_DIR"

case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) printf '[!] Add this directory to PATH: %s\n' "$BIN_DIR" ;;
esac

if [ "$WITH_LIBS" -eq 1 ]; then
    "$ROOT_DIR/scripts/install-libs.sh" --arch "$ARCH" --dest "$LIBC_HOME"
fi
