#!/bin/sh
# Installs Ichor, or updates it:
#   curl -fsSL https://ichor.ben-soussan.com/install.sh | sh
# Removes it:
#   curl -fsSL https://ichor.ben-soussan.com/install.sh | sh -s -- uninstall
#
# It downloads the app from the releases of github.com/nathbns/ichor, checks it, puts it in /Applications,
# links the `ichor` command into ~/.local/bin and opens the app. It never asks for your password.
#
# A copy comes with the app, which runs it with `update` when you click its button.
set -eu

from="${ICHOR_FROM:-https://github.com/nathbns/ichor/releases/latest/download}"
bin="$HOME/.local/bin"

quiet=""
say() { [ -n "$quiet" ] || printf '%s\n' "$*"; }
stop() { printf 'ichor: %s\n' "$*" >&2; exit 1; }

# Asks it to quit, and waits until it has. Without -a, the app that started this script would be spared.
quit_app() {
    pkill -a -x ichor 2>/dev/null || return 0
    n=0
    while pgrep -a -x ichor >/dev/null 2>&1 && [ $n -lt 20 ]; do sleep 0.2; n=$((n + 1)); done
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
    for at in "$bin"/claude-* "$bin"/codex-*; do
        if [ -f "$at" ] && [ ! -L "$at" ] && head -n 2 "$at" | grep -q '^# Written by Ichor'; then rm -f "$at"; fi
    done
    rm -rf "$HOME/Library/Caches/Ichor"
    say "Ichor is gone. Your settings and your keys are still in ~/.config/ichor,"
    say "and your history in ~/Library/Application Support/Ichor."
}

# Downloads the app and checks it, into $tmp/app.
fetch() {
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
}

# Puts it in $to. The one that runs is only touched once the new one is beside it.
pour() {
    [ -w "$to" ] || stop "$to cannot be written to, nothing was changed"
    rm -rf "$to/.Ichor.new"
    ditto "$tmp/app/Ichor.app" "$to/.Ichor.new" || { rm -rf "$to/.Ichor.new"; stop "there is no room in $to, nothing was changed"; }
    quit_app
    rm -rf "$to/Ichor.app"
    mv "$to/.Ichor.new" "$to/Ichor.app"
}

# From the app, which is gone before the end: nothing more can be said to it. It opens again with
# `updated`, which every version after 0.4.0 has to know.
update() {
    quiet=yes
    to="${0%/Ichor.app/Contents/Resources/install.sh}"
    [ "$to" != "$0" ] || stop "only the app asks for this"
    fetch
    pour
    open "$to/Ichor.app" --args updated
}

install() {
    fetch
    to="$(folder)"
    say "  Pouring into $to"
    mkdir -p "$to" "$bin"
    pour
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
        update) update ;;
        *) stop "it knows install and uninstall, not $1" ;;
    esac
}

# The last line runs it all: a download cut short does nothing.
main "$@"
