#!/bin/bash
# WLAN watchdog of the weather station (CLAUDE.md §7), run every 5 minutes by
# wlan-watchdog.timer as root. Logs go to the journal: journalctl -u wlan-watchdog
#
#   internet reachable          -> nothing to do (no log line)
#   only the router reachable   -> WLAN works, the internet is down: nothing to do
#   router not reachable either -> switch the WLAN off and on; if that does not help,
#                                  restart NetworkManager
#
# --dry-run only logs what would be done. --simulate-offline pretends that nothing
# is reachable (use together with --dry-run to test the decision without risk).
set -u

DRY_RUN=0
SIMULATE_OFFLINE=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --simulate-offline) SIMULATE_OFFLINE=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

INTERNET_HOSTS=(1.1.1.1 8.8.8.8)
RECOVERY_WAIT_SECONDS=30

reachable() {
  [ "$SIMULATE_OFFLINE" -eq 1 ] && return 1
  ping -c 1 -W 5 "$1" > /dev/null 2>&1
}

internet_up() {
  local host
  for host in "${INTERNET_HOSTS[@]}"; do
    reachable "$host" && return 0
  done
  return 1
}

router_up() {
  local gateway
  gateway=$(ip route show default 2> /dev/null | awk '/^default/ { print $3; exit }')
  [ -n "$gateway" ] && reachable "$gateway"
}

run() {
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "dry run: would run: $*"
  else
    "$@"
  fi
}

if internet_up; then
  [ "$DRY_RUN" -eq 1 ] && echo "dry run: internet reachable, nothing to do"
  exit 0
fi

if router_up; then
  echo "WLAN connected, but the internet is unreachable; nothing to do"
  exit 0
fi

echo "router unreachable: switching the WLAN off and on"
run nmcli radio wifi off
run sleep 5
run nmcli radio wifi on
[ "$DRY_RUN" -eq 1 ] || sleep "$RECOVERY_WAIT_SECONDS"

if router_up; then
  echo "connection restored"
  exit 0
fi

echo "still no connection: restarting NetworkManager"
run systemctl restart NetworkManager
