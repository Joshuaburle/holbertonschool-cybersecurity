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

readonly LOG_FILE

log() {
    printf '[%(%Y-%m-%dT%H:%M:%S%z)T] %s\n' -1 "$*" >> "$LOG_FILE"
}

if ! log 'Hardening framework initialized'; then
    printf 'Error: cannot write to %s.\n' "$LOG_FILE" >&2
    exit 1
fi

die() {
    printf 'Error: %s\n' "$*" >&2
    log "ERROR: $*" || :
    exit 1
}

trap 'status=$?; die "Failure in ${BASH_SOURCE[0]} at line $LINENO (status $status)"' ERR

exec 9>/run/lock/hardening.lock
flock -n 9 || die 'Another hardening run is already in progress'

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT

log 'Configuration loaded'

modules=(network ssh identity system)
for module in "${modules[@]}"; do
    library="$project_dir/lib/$module.sh"
    if [[ ! -f $library || ! -r $library ]] || ! bash -n "$library"; then
        die "Invalid module: $module"
    fi
done

for module in "${modules[@]}"; do
    source "$project_dir/lib/$module.sh"
    log "Module loaded: $module"
done

validate_config

approved=()
if (( $# > 0 )); then
    [[ $1 == --approve-deletion && $# -gt 1 ]] ||
        die 'Usage: harden.sh [--approve-deletion USER ...]'
    shift
    approved=("$@")
fi

collect_deletion_candidates
require_deletion_approval

harden_system
harden_network
harden_ssh
harden_identity

log 'Hardening framework completed'
