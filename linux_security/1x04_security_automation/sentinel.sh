#!/bin/bash

config="$(dirname -- "${BASH_SOURCE[0]}")/sentinel.conf"

if [[ ! -f "$config" || ! -r "$config" ]]; then
    echo "Missing or unreadable configuration: $config" >&2
    exit 1
fi

unset SERVICES FILES_TO_WATCH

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

check_services
