#!/bin/bash
# Network watchdog: if the LNbits server can't be resolved, restart Wi-Fi.
# Meant to run from root's crontab every few minutes, e.g.:
# */5 * * * * /home/satoshi/nervenectar/network-watchdog.sh >> /home/satoshi/nervenectar/network-watchdog.log 2>&1

# The hostname is taken from BITCOIN_SWITCH_WS in the .env next to this script,
# or can be passed as the first argument.
DIR="$(cd "$(dirname "$0")" && pwd)"
LOGFILE="$DIR/network-watchdog.log"
HOST="$1"

# Write to the system journal and to a log file next to this script
log() {
    logger -t network-watchdog "$1"
    echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOGFILE"
}

if [ -z "$HOST" ] && [ -f "$DIR/.env" ]; then
    HOST=$(grep -E '^BITCOIN_SWITCH_WS=' "$DIR/.env" | tail -n 1 | cut -d= -f2- | tr -d "\"' " | cut -d/ -f3)
fi
if [ -z "$HOST" ]; then
    log "No host found, set BITCOIN_SWITCH_WS in .env or pass a host"
    exit 1
fi

# Retry once before acting, so a short blip doesn't trigger a reconnect
for attempt in 1 2; do
    getent hosts "$HOST" > /dev/null && exit 0
    sleep 10
done

log "Cannot resolve $HOST, restarting Wi-Fi"
nmcli radio wifi off
sleep 5
nmcli radio wifi on

# Record whether the restart helped
sleep 30
if getent hosts "$HOST" > /dev/null; then
    log "Connection restored"
else
    log "Still cannot resolve $HOST after restarting Wi-Fi"
    # Only reboot if DNS is down entirely, and not more than once per 15 minutes
    uptime_s=$(cut -d. -f1 /proc/uptime)
    if getent hosts google.com > /dev/null; then
        log "google.com resolves, so the Pi is online; not rebooting"
    elif [ "$uptime_s" -le 900 ]; then
        log "Up for only ${uptime_s}s; not rebooting yet"
    else
        log "No DNS at all, rebooting"
        /usr/sbin/reboot
    fi
fi
