#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: harden.sh must be run as root.' >&2
    exit 1
fi

set -Eeuo pipefail
umask 027

readonly LOG_FILE=/var/log/hardening.log

log() {
    printf '[%(%Y-%m-%dT%H:%M:%S%z)T] %s\n' -1 "$*" >> "$LOG_FILE"
}

if ! log 'Hardening framework initialized'; then
    printf 'Error: cannot write to %s.\n' "$LOG_FILE" >&2
    exit 1
fi

report_error() {
    local status=$1 line=$2
    local message="Error: harden.sh failed at line $line (exit $status)."

    trap - ERR
    printf '%s\n' "$message" >&2
    log "$message" || :
    exit "$status"
}

trap 'report_error "$?" "$LINENO"' ERR

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)

source "$project_dir/config/harden.cfg"
log 'Configuration loaded'

for module in network ssh identity system; do
    source "$project_dir/lib/$module.sh"
    log "Module loaded: $module"
done

validate_ssh_config
log 'Hardening framework completed'
