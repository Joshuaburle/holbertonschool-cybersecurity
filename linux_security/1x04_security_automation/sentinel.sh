#!/bin/bash

config="$(dirname -- "${BASH_SOURCE[0]}")/sentinel.conf"

if [[ ! -f "$config" || ! -r "$config" ]]; then
    echo "Missing or unreadable configuration: $config" >&2
    exit 1
fi

unset SERVICES FILES_TO_WATCH GOLD_DIR

if ! source "$config"; then
    echo "Could not load configuration: $config" >&2
    exit 1
fi

for name in SERVICES FILES_TO_WATCH; do
    if [[ $(declare -p "$name" 2>/dev/null) != "declare -a $name="* ]]; then
        echo "$name must be defined as an array" >&2
        exit 1
    fi
done

check_services() {
    local svc start_command
    local result=0

    for svc in "${SERVICES[@]}"; do
        if pgrep -f -- "$svc" > /dev/null; then
            echo "OK: $svc is running"
        else
            printf -v start_command 'service %q start' "$svc"

            if eval "$start_command" > /dev/null &&
                pgrep -f -- "$svc" > /dev/null; then
                echo "FIXED: Restarted $svc"
            else
                echo "ERROR: Could not start $svc" >&2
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
        echo "ERROR: GOLD_DIR is missing from the configuration" >&2
        return 1
    fi

    for file in "${FILES_TO_WATCH[@]}"; do
        golden="$GOLD_DIR/${file##*/}.gold"

        if ! golden_hash=$(md5sum < "$golden"); then
            echo "ERROR: Could not hash golden copy: $golden" >&2
            result=1
            continue
        fi

        if ! live_hash=$(md5sum < "$file"); then
            echo "ERROR: Could not hash $file" >&2
            result=1
            continue
        fi

        if [[ "$live_hash" == "$golden_hash" ]]; then
            echo "OK: $file integrity verified"
        elif cp -- "$golden" "$file"; then
            echo "FIXED: Restored $file"
        else
            echo "ERROR: Could not restore $file" >&2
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
        echo "ERROR: ALLOWED_PORTS must be a non-empty array" >&2
        return 1
    fi

    if ! listeners=$(ss -Hltnp); then
        echo "ERROR: Could not list TCP listeners" >&2
        return 1
    fi

    if [[ -z "$listeners" ]]; then
        return 0
    fi

    while read -r _ _ _ address _ owners; do
        port="${address##*:}"

        for allowed in "${ALLOWED_PORTS[@]}"; do
            if [[ "$port" == "$allowed" ]]; then
                continue 2
            fi
        done

        if [[ ! "$owners" =~ pid=([0-9]+) ]]; then
            echo "ERROR: Could not identify the process on port $port" >&2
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
                echo "ALERT: Killed rogue process on port $port"
            else
                echo "ERROR: Could not kill process $pid on port $port" >&2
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
