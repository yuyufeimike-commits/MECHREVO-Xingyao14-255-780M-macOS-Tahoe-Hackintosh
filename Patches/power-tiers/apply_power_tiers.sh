#!/bin/bash
# Install/refresh the local phxcppcd daemon (adds software 10/15/28W RSMU power tiers + zc latch fix)
# and restart it. No reboot needed. Run as root, or double-click via osascript admin prompt.
set -uo pipefail
PATH=/usr/bin:/bin:/usr/sbin:/sbin
HERE="$(cd "$(/usr/bin/dirname "$0")" && /bin/pwd)"
SRC="$HERE/phxcppcd.sh"
DST="/Users/Shared/gpu/phxcppcd.sh"
CTL="/Users/Shared/gpu/ctl"
[ "$(/usr/bin/id -u)" = 0 ] || { /bin/echo "need root"; exit 1; }
[ -f "$SRC" ] || { /bin/echo "missing $SRC"; exit 1; }
/bin/bash -n "$SRC" || { /bin/echo "syntax error"; exit 1; }
/bin/cp "$SRC" "${DST}.new.$$" && /bin/chmod 755 "${DST}.new.$$" && /bin/mv -f "${DST}.new.$$" "$DST" || { /bin/echo "copy failed"; exit 1; }
/usr/sbin/chown root:wheel "$DST"
# default tier 15W if unset
if [ ! -f "$CTL/power-tier" ]; then /bin/echo 15 > "$CTL/power-tier"; /usr/sbin/chown mike:staff "$CTL/power-tier" 2>/dev/null || true; fi
echo 0 > "$CTL/rsmu-auto"; /usr/sbin/chown mike:staff "$CTL/rsmu-auto" 2>/dev/null || true
/bin/launchctl kickstart -k system/local.phxcppcd >/dev/null 2>&1 || {
  /bin/launchctl bootout system/local.phxcppcd >/dev/null 2>&1 || true
  /bin/launchctl bootstrap system /Library/LaunchDaemons/local.phxcppcd.plist >/dev/null 2>&1 || true
}
/bin/sleep 3
/bin/echo "POWER_TIERS_INSTALLED tier=$(/bin/cat "$CTL/power-tier" 2>/dev/null) active=$(/bin/cat "$CTL/power-tier-active" 2>/dev/null)"
/bin/cat /Users/Shared/gpu/daemon-state 2>/dev/null
