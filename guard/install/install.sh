#!/bin/bash
# One-time install. There is no uninstall script: use "sudo notchguardctl uninstall" (24 h wait).
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "run with sudo"; exit 1; }
HERE="$(cd "$(dirname "$0")/.." && pwd)"
REL="$HERE/.build/release"
PLIST=/Library/LaunchDaemons/com.kunj.notchguard.plist
SUP="/Library/Application Support/NotchGuard"

[[ -e $PLIST ]] && { echo "already installed"; exit 1; }
[[ -x $REL/notchguardd && -x $REL/notchguardctl ]] || { echo "build first (not as root): cd guard && swift build -c release"; exit 1; }

install -d -o root -g wheel -m 755 "$SUP" "$SUP/bin" /usr/local/bin
install -o root -g wheel -m 755 "$REL/notchguardd" "$SUP/bin/notchguardd"
install -o root -g wheel -m 755 "$REL/notchguardctl" /usr/local/bin/notchguardctl

if ! "$SUP/bin/notchguardd" --install; then
    echo "install failed (see error above)"
    rm -rf "$SUP" /usr/local/bin/notchguardctl
    exit 1
fi

install -o root -g wheel -m 644 "$HERE/install/com.kunj.notchguard.plist" "$PLIST"
launchctl bootstrap system "$PLIST"
/usr/local/bin/notchguardctl status
