#!/bin/sh
# Installs Ichor, or updates it:
#   curl -fsSL https://ichor.ben-soussan.com/install.sh | sh
# Removes it:
#   curl -fsSL https://ichor.ben-soussan.com/install.sh | sh -s -- uninstall
#
# It downloads the app from the releases of github.com/nathbns/ichor, checks it, puts it in /Applications,
# links the `ichor` command into ~/.local/bin and opens the app. It never asks for your password.
set -eu

from="${ICHOR_FROM:-https://github.com/nathbns/ichor/releases/latest/download}"
bin="$HOME/.local/bin"

say() { printf '%s\n' "$*"; }
stop() { printf 'ichor: %s\n' "$*" >&2; exit 1; }

# Asks it to quit, and waits until it has.
quit_app() {
    pkill -x ichor 2>/dev/null || return 0
    n=0
    while pgrep -x ichor >/dev/null 2>&1 && [ $n -lt 20 ]; do sleep 0.2; n=$((n + 1)); done
}

folder() {
    if [ -n "${ICHOR_TO:-}" ]; then say "$ICHOR_TO"
    elif [ -w /Applications ]; then say /Applications
    else say "$HOME/Applications"; fi
}

uninstall() {
    quit_app
    for at in "$(folder)" "$HOME/Applications"; do rm -rf "$at/Ichor.app"; done
    if [ -L "$bin/ichor" ]; then rm -f "$bin/ichor"; fi
    rm -rf "$HOME/Library/Caches/Ichor"
    say "Ichor is gone. Your settings and your keys are still in ~/.config/ichor,"
    say "and your history in ~/Library/Application Support/Ichor."
}

install() {
    [ "$(uname -s)" = Darwin ] || stop "it only runs on a Mac"
    [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ] || stop "it needs a Mac with an Apple chip"
    [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 15 ] || stop "it needs macOS 15 or later"

    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    say "  Downloading"
    curl -fsSL "$from/Ichor.zip" -o "$tmp/Ichor.zip" || stop "could not download $from/Ichor.zip"
    curl -fsSL "$from/Ichor.zip.sha256" -o "$tmp/Ichor.zip.sha256" || stop "could not download its checksum"
    say "  Checking"
    (cd "$tmp" && shasum -a 256 -c Ichor.zip.sha256 >/dev/null 2>&1) || stop "the download is damaged, nothing was changed"
    ditto -x -k "$tmp/Ichor.zip" "$tmp/app"
    codesign --verify --strict "$tmp/app/Ichor.app" 2>/dev/null || stop "the app is damaged, nothing was changed"

    to="$(folder)"
    say "  Pouring into $to"
    mkdir -p "$to" "$bin"
    quit_app
    rm -rf "$to/Ichor.app"
    ditto "$tmp/app/Ichor.app" "$to/Ichor.app"
    ln -sf "$to/Ichor.app/Contents/MacOS/ichor" "$bin/ichor"
    open "$to/Ichor.app"

    cat <<'VIAL'

      #%###
     (#%@%#)
      |   |
    .:'   ':.
   |         |
   |~~~~~~~~~|
   |#%@%##%#%|   Ichor is in your menu bar.
   |%#@o##%##|   Click the vial.
   |#%@%#%##%|
   `#%##%#%##'

VIAL
    case ":$PATH:" in *":$bin:"*) ;; *) say "For the ichor command, add ~/.local/bin to your PATH." ;; esac
}

main() {
    case "${1:-install}" in
        install) install ;;
        uninstall) uninstall ;;
        *) stop "it knows install and uninstall, not $1" ;;
    esac
}

# The last line runs it all: a download cut short does nothing.
main "$@"
