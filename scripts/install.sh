#!/bin/sh
# FirmwareMaestro CLI installer
# Usage: curl -fsSL https://firmwaremaestro.com/install.sh | sh
#
# Environment variables:
#   FWM_INSTALL  - installation directory (default: $HOME/.fwm)
#   FWM_VERSION  - specific version to install (default: latest)

set -eu

REPO="nabeelahmed27/fwm"
INSTALL_DIR="${FWM_INSTALL:-$HOME/.fwm}"
BIN_DIR="$INSTALL_DIR/bin"
COMPLETIONS_DIR="$INSTALL_DIR/completions"

info() {
    printf '  \033[1;36m%s\033[0m %s\n' "$1" "$2"
}

error() {
    printf '  \033[1;31merror:\033[0m %s\n' "$1" >&2
    exit 1
}

detect_platform() {
    OS="$(uname -s)"
    ARCH="$(uname -m)"

    case "$OS" in
        Linux*)  OS="linux" ;;
        Darwin*) OS="darwin" ;;
        *)       error "Unsupported OS: $OS" ;;
    esac

    case "$ARCH" in
        x86_64|amd64)  ARCH="x86_64" ;;
        aarch64|arm64) ARCH="aarch64" ;;
        *)             error "Unsupported architecture: $ARCH" ;;
    esac

    case "${OS}-${ARCH}" in
        darwin-x86_64)  TARGET="x86_64-apple-darwin" ;;
        darwin-aarch64) TARGET="aarch64-apple-darwin" ;;
        linux-x86_64)   TARGET="x86_64-unknown-linux-musl" ;;
        linux-aarch64)  TARGET="aarch64-unknown-linux-musl" ;;
        *)              error "Unsupported platform: ${OS}-${ARCH}" ;;
    esac

    info "Platform" "${OS}/${ARCH} -> ${TARGET}"
}

get_latest_version() {
    if [ -n "${FWM_VERSION:-}" ]; then
        VERSION="$FWM_VERSION"
        info "Version" "$VERSION (pinned)"
        return
    fi

    VERSION=$(curl -fsSLI -o /dev/null -w '%{url_effective}' \
        "https://github.com/${REPO}/releases/latest" 2>/dev/null | \
        sed 's|.*/tag/||')

    if [ -z "$VERSION" ] || [ "$VERSION" = "https://github.com/${REPO}/releases" ]; then
        error "Failed to determine latest version. Set FWM_VERSION to install a specific version."
    fi

    info "Version" "$VERSION (latest)"
}

download_and_verify() {
    ARCHIVE="fwm-${VERSION}-${TARGET}.tar.gz"
    URL="https://github.com/${REPO}/releases/download/${VERSION}/${ARCHIVE}"
    CHECKSUMS_URL="https://github.com/${REPO}/releases/download/${VERSION}/checksums-sha256.txt"

    TMPDIR=$(mktemp -d)
    trap 'rm -rf "$TMPDIR"' EXIT

    info "Downloading" "$URL"
    curl -fsSL -o "$TMPDIR/$ARCHIVE" "$URL" || error "Download failed. Check that version ${VERSION} exists."

    info "Verifying" "SHA256 checksum"
    curl -fsSL -o "$TMPDIR/checksums-sha256.txt" "$CHECKSUMS_URL" || error "Failed to download checksums."

    EXPECTED=$(grep "$ARCHIVE" "$TMPDIR/checksums-sha256.txt" | awk '{print $1}')
    if [ -z "$EXPECTED" ]; then
        error "No checksum found for $ARCHIVE"
    fi

    if command -v sha256sum >/dev/null 2>&1; then
        ACTUAL=$(sha256sum "$TMPDIR/$ARCHIVE" | awk '{print $1}')
    elif command -v shasum >/dev/null 2>&1; then
        ACTUAL=$(shasum -a 256 "$TMPDIR/$ARCHIVE" | awk '{print $1}')
    else
        error "No sha256sum or shasum found. Cannot verify checksum."
    fi

    if [ "$EXPECTED" != "$ACTUAL" ]; then
        error "Checksum mismatch!\n  Expected: $EXPECTED\n  Actual:   $ACTUAL"
    fi

    info "Checksum" "verified"
}

install_binary() {
    mkdir -p "$BIN_DIR"
    mkdir -p "$COMPLETIONS_DIR"

    info "Installing" "$BIN_DIR/fwm"
    tar xzf "$TMPDIR/$ARCHIVE" -C "$TMPDIR"
    cp "$TMPDIR/fwm" "$BIN_DIR/fwm"
    chmod +x "$BIN_DIR/fwm"

    # Install completions if present
    if [ -d "$TMPDIR/completions" ]; then
        cp -r "$TMPDIR/completions/"* "$COMPLETIONS_DIR/" 2>/dev/null || true
        info "Completions" "installed to $COMPLETIONS_DIR"
    fi
}

add_to_path() {
    case ":$PATH:" in
        *":$BIN_DIR:"*) return ;;
    esac

    SHELL_NAME=$(basename "${SHELL:-/bin/sh}")

    case "$SHELL_NAME" in
        zsh)
            PROFILE="$HOME/.zshrc"
            ;;
        bash)
            if [ -f "$HOME/.bashrc" ]; then
                PROFILE="$HOME/.bashrc"
            else
                PROFILE="$HOME/.profile"
            fi
            ;;
        fish)
            FISH_CONFIG="$HOME/.config/fish/conf.d/fwm.fish"
            mkdir -p "$(dirname "$FISH_CONFIG")"
            if [ ! -f "$FISH_CONFIG" ] || ! grep -q "$BIN_DIR" "$FISH_CONFIG" 2>/dev/null; then
                printf 'set -gx PATH "%s" $PATH\n' "$BIN_DIR" > "$FISH_CONFIG"
                info "PATH" "added to $FISH_CONFIG"
            fi
            return
            ;;
        *)
            PROFILE="$HOME/.profile"
            ;;
    esac

    if [ -f "$PROFILE" ] && grep -q "$BIN_DIR" "$PROFILE" 2>/dev/null; then
        return
    fi

    printf '\n# FirmwareMaestro CLI\nexport PATH="%s:$PATH"\n' "$BIN_DIR" >> "$PROFILE"
    info "PATH" "added to $PROFILE"
}

main() {
    printf '\n  \033[1mFirmwareMaestro CLI Installer\033[0m\n\n'

    detect_platform
    get_latest_version
    download_and_verify
    install_binary
    add_to_path

    printf '\n  \033[1;32mInstalled successfully!\033[0m\n'
    printf '  Run \033[1mfwm --help\033[0m to get started.\n'

    case ":$PATH:" in
        *":$BIN_DIR:"*) ;;
        *) printf '  Restart your shell or run: \033[1mexport PATH="%s:$PATH"\033[0m\n' "$BIN_DIR" ;;
    esac

    printf '\n'
}

main
