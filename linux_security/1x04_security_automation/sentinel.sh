#!/bin/bash

config_file="./sentinel.conf"

# Check that the configuration file exists and is readable
if [ ! -f "$config_file" ] || [ ! -r "$config_file" ]; then
    echo "ERROR: Configuration file is missing or unreadable" >&2
    exit 1
fi

# Load the configuration variables
if ! source "$config_file"; then
    echo "ERROR: Failed to load configuration" >&2
    exit 1
fi

# Validate required configuration variables
for required_var in SERVICES FILES_TO_WATCH ALLOWED_PORTS; do
    if ! declare -p "$required_var" >/dev/null 2>&1; then
        echo "ERROR: $required_var is not defined" >&2
        exit 1
    fi
done

# Write structured JSON logs
log() {
    local timestamp component target status details

    # Generate the UTC timestamp and retrieve arguments
    timestamp=$(date -u +%FT%TZ)
    component="$1"
    target="$2"
    status="$3"
    details="$4"

    # Append a JSON entry to the log file
    printf "{\"timestamp\":\"%s\",\"component\":\"%s\",\"target\":\"%s\",\"status\":\"%s\",\"details\":\"%s\"}\n" \
    "$timestamp" "$component" "$target" "$status" "$details" >> /var/log/sentinel.log
}

# Monitor and restart configured services
check_services() {
    local svc

    # Iterate through the configured services
    for svc in "${SERVICES[@]}"; do

        # Check whether the service is running
        if pgrep -f "$svc" >/dev/null; then
            echo "OK: $svc is running"
            log "SERVICE" "$svc" "OK" "$svc is running"
        else
            # Attempt to restart the stopped service
            if eval "$svc"; then
                echo "FIXED: Restarted $svc"
                log "SERVICE" "$svc" "FIXED" "Restarted $svc"
            else
                echo "ERROR: Failed to restart $svc" >&2
                log "SERVICE" "$svc" "ALERT" "Failed to restart $svc"
            fi
        fi
    done
}

# Verify and restore the integrity of critical files
check_integrity() {
    local file filename golden_file file_hash golden_hash

    # Detect failures within pipelines
    set -o pipefail

    # Iterate through the configured files
    for file in "${FILES_TO_WATCH[@]}"; do

        # Build the golden copy path
        filename=$(basename "$file")
        golden_file="/var/backups/sentinel/${filename}.gold"

        # Calculate the MD5 hashes
        if ! file_hash=$(md5sum "$file" | awk '{print $1}') ||
           ! golden_hash=$(md5sum "$golden_file" | awk '{print $1}'); then
            echo "ERROR: Failed to calculate hashes for $file" >&2
            log "INTEGRITY" "$file" "ALERT" "Failed to calculate hashes"
            return 1
        fi

        # Compare the file with its golden copy
        if [ "$file_hash" != "$golden_hash" ]; then

            # Restore the modified file
            if cp "$golden_file" "$file"; then
                echo "FIXED: Restored $file"
                log "INTEGRITY" "$file" "FIXED" "Restored $file"
            else
                echo "ERROR: Failed to restore $file" >&2
                log "INTEGRITY" "$file" "ALERT" "Failed to restore $file"
                return 1
            fi
        else
            echo "OK: $file integrity verified"
            log "INTEGRITY" "$file" "OK" "integrity verified"
        fi
    done
}

# Detect and close unauthorized listening sockets
check_ports() {
    local port allowed allowed_port

    # Extract listening TCP ports from IPv4 and IPv6 addresses
    for port in $(ss -lntp | awk 'NR > 1 {print $4}' | awk -F ':' '{print $NF}'); do

        # Check whether the port is allowed
        allowed=false

        for allowed_port in "${ALLOWED_PORTS[@]}"; do
            if [ "$port" = "$allowed_port" ]; then
                allowed=true
                break
            fi
        done

        # Attempt to close unauthorized sockets
        if [ "$allowed" = false ]; then
            if ss -K sport = ":$port" 2>/dev/null; then
                echo "ALERT: Killed rogue process on port $port"
                log "PORT" "$port" "ALERT" "Killed rogue process on port $port"
            else
                echo "ERROR: Failed to close socket on port $port" >&2
                log "PORT" "$port" "ALERT" "Failed to close socket on port $port"
            fi
        fi
    done
}

# Run service health checks
check_services

# Run file integrity checks
check_integrity

# Run network policy checks
check_ports
