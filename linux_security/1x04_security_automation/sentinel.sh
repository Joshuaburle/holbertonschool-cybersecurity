#!/bin/bash

log() {
    local component="$1"
    local target="$2"
    local status="$3"
    local details="$4"

    python3 - "$component" "$target" "$status" "$details" \
        >> /var/log/sentinel.log <<'PYTHON'
import json
import sys
from datetime import datetime, timezone

component, target, status, details = sys.argv[1:]

print(json.dumps({
    "timestamp": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "component": component,
    "target": target,
    "status": status,
    "details": details,
}))
PYTHON
}

config="$(dirname -- "${BASH_SOURCE[0]}")/sentinel.conf"

if [[ ! -f "$config" || ! -r "$config" ]]; then
    log INTEGRITY "$config" ALERT "Missing or unreadable configuration"
    exit 1
fi

unset SERVICES FILES_TO_WATCH GOLD_DIR ALLOWED_PORTS

if ! source "$config"; then
    log INTEGRITY "$config" ALERT "Could not load configuration"
    exit 1
fi

for name in SERVICES FILES_TO_WATCH; do
    if [[ $(declare -p "$name" 2>/dev/null) != "declare -a $name="* ]]; then
        log INTEGRITY "$config" ALERT "$name must be defined as an array"
        exit 1
    fi
done

check_services() {
    local svc start_command
    local result=0

    for svc in "${SERVICES[@]}"; do
        if pgrep -f -- "$svc" > /dev/null; then
            log SERVICE "$svc" OK "Service is running" || result=1
        else
            printf -v start_command 'service %q start' "$svc"

            if eval "$start_command" > /dev/null &&
                pgrep -f -- "$svc" > /dev/null; then
                log SERVICE "$svc" FIXED "Restarted service" || result=1
            else
                log SERVICE "$svc" ALERT "Could not start service"
                result=1
            fi
        fi
    done

    return "$result"
}

check_integrity() {
    local file golden live_hash golden_hash
    local result=0

    if [[ -z "$GOLD_DIR" ]]; then
        log INTEGRITY GOLD_DIR ALERT "Missing configuration value"
        return 1
    fi

    for file in "${FILES_TO_WATCH[@]}"; do
        golden="$GOLD_DIR/${file##*/}.gold"

        if ! golden_hash=$(md5sum < "$golden"); then
            log INTEGRITY "$file" ALERT "Could not hash golden copy: $golden"
            result=1
            continue
        fi

        if ! live_hash=$(md5sum < "$file"); then
            log INTEGRITY "$file" ALERT "Could not hash live file"
            result=1
            continue
        fi

        if [[ "$live_hash" == "$golden_hash" ]]; then
            log INTEGRITY "$file" OK "Integrity verified" || result=1
        elif cp -- "$golden" "$file"; then
            log INTEGRITY "$file" FIXED "Restored golden copy" || result=1
        else
            log INTEGRITY "$file" ALERT "Could not restore file"
            result=1
        fi
    done

    return "$result"
}

check_ports() {
    local listeners address port owners allowed pid
    local result=0
    local -A killed=()

    if [[ $(declare -p ALLOWED_PORTS 2>/dev/null) != "declare -a ALLOWED_PORTS="* ]] ||
        (( ${#ALLOWED_PORTS[@]} == 0 )); then
        log PORT ALLOWED_PORTS ALERT "Expected a non-empty array"
        return 1
    fi

    if ! listeners=$(ss -Hltnp); then
        log PORT TCP ALERT "Could not list TCP listeners"
        return 1
    fi

    if [[ -z "$listeners" ]]; then
        log PORT TCP OK "No TCP listeners found"
        return "$?"
    fi

    while read -r _ _ _ address _ owners; do
        port="${address##*:}"

        for allowed in "${ALLOWED_PORTS[@]}"; do
            if [[ "$port" == "$allowed" ]]; then
                log PORT "$port" OK "Port is allowed" || result=1
                continue 2
            fi
        done

        if [[ ! "$owners" =~ pid=([0-9]+) ]]; then
            log PORT "$port" ALERT "Could not identify the listening process"
            result=1
            continue
        fi

        while [[ "$owners" =~ pid=([0-9]+) ]]; do
            pid="${BASH_REMATCH[1]}"
            owners="${owners#*"pid=$pid"}"

            if [[ -n "${killed[$pid]}" ]]; then
                continue
            fi

            if kill -KILL -- "$pid"; then
                killed[$pid]=1
                log PORT "$port" ALERT "Killed rogue process" || result=1
            else
                log PORT "$port" ALERT "Could not kill process $pid"
                result=1
            fi
        done
    done <<< "$listeners"

    return "$result"
}

status=0
check_services || status=1
check_integrity || status=1
check_ports || status=1
exit "$status"
