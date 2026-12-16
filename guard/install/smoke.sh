#!/bin/bash
# Post-install check. Needs no root. Never prints a blocked domain name.
set -uo pipefail
SUP="/Library/Application Support/NotchGuard"
ok=1
d=$(head -1 "$SUP/blocklist.txt")
if dscacheutil -q host -a name "$d" | grep -q "ip_address: 0.0.0.0"; then echo "domain #1 blocked"; else echo "FAIL: domain #1 not blocked"; ok=0; fi
want=$'1.1.1.3\n1.0.0.3\n2606:4700:4700::1113\n2606:4700:4700::1003'
if [[ "$(networksetup -getdnsservers Wi-Fi)" == "$want" ]]; then echo "Wi-Fi DNS filtered"; else echo "FAIL: Wi-Fi DNS"; ok=0; fi
if notchguardctl status | grep -q "enabled: true"; then echo "enabled"; else echo "FAIL: not enabled"; ok=0; fi
last=$(plutil -extract lastRunAt raw -o - "$SUP/state.json")
age=$(( $(date +%s) - $(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$last" +%s) ))
if (( age < 120 )); then echo "daemon ran ${age}s ago"; else echo "FAIL: last run ${age}s ago"; ok=0; fi
(( ok )) && echo "smoke: ok" || { echo "smoke: FAILED"; exit 1; }
