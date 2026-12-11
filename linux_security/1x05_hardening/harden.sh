#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: harden.sh must be run as root.' >&2
    exit 1
fi

set -Eeuo pipefail
umask 027

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
config_file="$project_dir/config/harden.cfg"

if [[ ! -f $config_file || ! -r $config_file ]] || ! bash -n "$config_file"; then
    printf 'Error: invalid configuration file: %s\n' "$config_file" >&2
    exit 1
fi

source "$config_file"

if [[ -z ${LOG_FILE:-} ]]; then
    printf '%s\n' 'Error: LOG_FILE is missing from the configuration.' >&2
    exit 1
fi

log() {
    printf '[%(%Y-%m-%dT%H:%M:%S%z)T] %s\n' -1 "$*" >> "$LOG_FILE"
}

if ! log 'Hardening framework initialized'; then
    printf 'Error: cannot write to %s.\n' "$LOG_FILE" >&2
    exit 1
fi

fail() {
    printf 'Error: %s\n' "$*" >&2
    log "Error: $*" || :
    exit 1
}

trap 'fail "Unexpected failure at line $LINENO"' ERR
log 'Configuration loaded'

modules=(network ssh identity system)
for module in "${modules[@]}"; do
    library="$project_dir/lib/$module.sh"

    if [[ ! -f $library || ! -r $library ]] || ! bash -n "$library"; then
        fail "Invalid module: $module"
    fi
done

for module in "${modules[@]}"; do
    source "$project_dir/lib/$module.sh"
    log "Module loaded: $module"
done

validate_ssh_config
log 'Hardening framework completed'
