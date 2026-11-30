#!/usr/bin/env bash
#
# adacovex -- universal installer
#
# Downloads and installs the adacovex binary (with the `covex` alias) from
# the GitHub Releases of the repository it ships with.  Detects the OS and
# architecture, fetches the matching release bundle, and puts the binary in
# ~/.adacovex/bin (or $ADACOVEX_HOME/bin), adding it to PATH.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/bladeacer/adacovex/main/install.sh | bash
#   bash install.sh                      # latest release
#   bash install.sh v1.4.0               # a specific release tag
#   bash install.sh v1.4                 # the newest v1.4.y release
#   bash install.sh v1                   # the newest v1.x.y release
#   bash install.sh v1.4.0 /tmp/adacovex # a custom install prefix
#   bash install.sh --python-venv [DIR]  # bootstrap the Python tooling venv
#
# Environment:
#   ADACOVEX_HOME   Install prefix (default ~/.adacovex)
#   ADACOVEX_REPO   GitHub repo to fetch from (default bladeacer/adacovex)
#   ADACOVEX_VERSION Release to install: latest (default), vMAJOR,
#                    vMAJOR.MINOR, or an exact vX.Y.Z tag
#
set -euo pipefail

# --- Python tooling environment mode --------------------------------------
# `install.sh --python-venv [DIR]` creates the docs-bundling virtualenv
# (default: ./.venv) and installs requirements.txt into it.  This is the
# project-provided step of the documented bootstrap order for the Python
# tooling environment -- uv when present, else this script, else
# `python3 -m venv` -- and it needs a source checkout, because it reads the
# repository's requirements.txt (generated from pyproject.toml).  The release
# download below is skipped entirely in this mode.
if [ "${1:-}" = "--python-venv" ]; then
    VENV="${2:-./.venv}"
    HERE="$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo .)"
    REQS="$HERE/requirements.txt"
    if [ ! -f "$REQS" ]; then REQS="./requirements.txt"; fi
    if [ ! -f "$REQS" ]; then
        echo "error: requirements.txt not found; run this from a source checkout" >&2
        exit 1
    fi
    PYEXE="$(command -v python3 || command -v python || true)"
    if [ -z "$PYEXE" ]; then
        echo "error: no python3 or python on PATH" >&2
        exit 1
    fi
    echo "adacovex installer: bootstrapping the Python tooling venv"
    echo "  venv:  $VENV"
    echo "  deps:  $REQS"
    "$PYEXE" -m venv "$VENV"
    VPY="$VENV/bin/python"
    if [ ! -x "$VPY" ]; then VPY="$VENV/Scripts/python.exe"; fi
    "$VPY" -m pip install --quiet -r "$REQS"
    echo "  installed into $VENV"
    echo "  activate with: . $VENV/bin/activate"
    exit 0
fi

REPO="${ADACOVEX_REPO:-bladeacer/adacovex}"
VERSION="${1:-${ADACOVEX_VERSION:-latest}}"
PREFIX="${ADACOVEX_HOME:-$HOME/.adacovex}"
BINDIR="$PREFIX/bin"

# --- toolchain prerequisites -------------------------------------------------
# adacovex itself is a self-contained binary, but the `prove` subcommand
# resolves gnatprove at run time (per-project manifest via `alr exec`, then
# $PATH, cached toolchain, download). Warn early if Alire is missing, because
# the proof run then has no `alr exec` fallback.
if ! command -v alr >/dev/null 2>&1; then
    echo "note: 'alr' (Alire) not found on PATH." >&2
    echo "  Install it with:  curl https://alire.ada.dev -sSf | sh" >&2
    echo "  'covex prove' then falls back to a gnatprove on PATH, a cached" >&2
    echo "  toolkit in the platform data directory, or an automatic download." >&2
    echo "" >&2
fi

# --- OS / architecture detection ------------------------------------------
detect_os() {
    case "$(uname -s)" in
        Linux)  echo linux ;;
        Darwin) echo macos ;;
        FreeBSD) echo freebsd ;;
        *) echo "error: unsupported OS: $(uname -s)" >&2; exit 1 ;;
    esac
}

detect_arch() {
    case "$(uname -m)" in
        x86_64|amd64) echo x86_64 ;;
        aarch64|arm64) echo aarch64 ;;
        *) echo "error: unsupported architecture: $(uname -m)" >&2; exit 1 ;;
    esac
}

OS="$(detect_os)"
ARCH="$(detect_arch)"

# --- resolve the release tag ----------------------------------------------
# An exact vX.Y.Z tag is used as given.  A floating form (latest, vMAJOR, or
# vMAJOR.MINOR) selects the highest published release that matches it, read
# from every release and version-sorted rather than from /releases/latest, so
# a maintenance release can never move a newer release backwards.
WANT="${VERSION#v}"
if printf '%s' "$WANT" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    VERSION="v$WANT"
else
    case "$WANT" in
        latest) PATTERN='^v[0-9]+\.[0-9]+\.[0-9]+$' ;;
        *.*)
            REF_RE="$(printf '%s' "$WANT" | sed 's/\./\\./g')"
            PATTERN="^v${REF_RE}\.[0-9]+$" ;;
        [0-9]*)
            REF_RE="$(printf '%s' "$WANT" | sed 's/\./\\./g')"
            PATTERN="^v${REF_RE}\.[0-9]+\.[0-9]+$" ;;
        *)
            echo "error: invalid version '$VERSION' (use latest, vMAJOR, vMAJOR.MINOR, or vX.Y.Z)" >&2
            exit 1 ;;
    esac
    TAGS=""
    PAGE=1
    while [ "$PAGE" -le 10 ]; do
        PAGE_JSON="$(curl -fsSL "https://api.github.com/repos/$REPO/releases?per_page=100&page=$PAGE")" || break
        PAGE_TAGS="$(printf '%s\n' "$PAGE_JSON" \
            | grep -oE '"tag_name": *"v[0-9]+\.[0-9]+\.[0-9]+"' \
            | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' || true)"
        if [ -z "$PAGE_TAGS" ]; then break; fi
        TAGS="$(printf '%s\n%s' "$TAGS" "$PAGE_TAGS")"
        if [ "$(printf '%s\n' "$PAGE_TAGS" | wc -l)" -lt 100 ]; then break; fi
        PAGE=$((PAGE + 1))
    done
    VERSION="$(printf '%s\n' "$TAGS" | grep -E "$PATTERN" | sort -V | tail -1 || true)"
    if [ -z "$VERSION" ]; then
        echo "error: no published $REPO release matches '$WANT'" >&2
        exit 1
    fi
fi

ASSET="adacovex-$VERSION.tar.gz"
URL="https://github.com/$REPO/releases/download/$VERSION/$ASSET"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

echo "adacovex installer: $OS/$ARCH"
echo "  repo:     $REPO"
echo "  version:  $VERSION"
echo "  asset:    $ASSET"
echo "  prefix:   $PREFIX"

mkdir -p "$BINDIR"

echo "  downloading $URL"
curl -fsSL "$URL" -o "$TMPDIR/$ASSET"
tar -xzf "$TMPDIR/$ASSET" -C "$TMPDIR"
cp "$TMPDIR/adacovex" "$BINDIR/adacovex"
chmod +x "$BINDIR/adacovex"
ln -sf adacovex "$BINDIR/covex"

# --- PATH setup ------------------------------------------------------------
if [[ ":$PATH:" != *":$BINDIR:"* ]]; then
    SHELL_RC="${SHELL_RC:-}"
    case "${SHELL:-bash}" in
        *zsh) SHELL_RC="${SHELL_RC:-$HOME/.zshrc}" ;;
        *fish) SHELL_RC="${SHELL_RC:-$HOME/.config/fish/config.fish}" ;;
        *) SHELL_RC="${SHELL_RC:-$HOME/.bashrc}" ;;
    esac
    if [ -f "$SHELL_RC" ]; then
        printf '\n# adacovex\nexport PATH="%s:$PATH"\n' "$BINDIR" >> "$SHELL_RC"
        echo "  added $BINDIR to PATH in $SHELL_RC"
    else
        echo "  PATH entry skipped (no shell rc at $SHELL_RC)"
    fi
    export PATH="$BINDIR:$PATH"
fi

echo ""
echo "Installed:"
echo "  $BINDIR/adacovex"
echo "  $BINDIR/covex -> adacovex"
echo ""
"$BINDIR/adacovex" --help >/dev/null 2>&1 || true
echo "Run 'adacovex --target=/path/to/project' (or 'covex') to assess a project."
