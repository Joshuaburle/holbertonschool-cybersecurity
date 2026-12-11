#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: harden.sh must be run as root.' >&2
    exit 1
fi

set -Eeuo pipefail
umask 027

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
config_file="$project_dir/config/harden.cfg"

if [[ ! -r $config_file ]] || ! bash -n "$config_file"; then
    printf 'Error: invalid configuration file: %s\n' "$config_file" >&2
    exit 1
fi

source "$config_file"
: "${LOG_FILE:?LOG_FILE is missing from the configuration}"

log() {
    printf '[%(%Y-%m-%dT%H:%M:%S%z)T] %s\n' -1 "$*" >> "$LOG_FILE"
}

fail() {
    audit_error=$*
    printf 'Error: %s\n' "$*" >&2
    log "[ERROR] $*" || :
    exit 1
}

die() {
    fail "$@"
}

log 'Hardening framework initialized'
trap 'status=$?; fail "Failure in ${BASH_SOURCE[0]} at line $LINENO (status $status)"' ERR

exec 9>/run/lock/hardening.lock
flock -n 9 || fail 'Another hardening run is already in progress'

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT

log 'Configuration loaded'
modules=(network ssh identity system)

for module in "${modules[@]}"; do
    library="$project_dir/lib/$module.sh"
    if [[ ! -r $library ]] || ! bash -n "$library"; then
        fail "Invalid module: $module"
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
        fail 'Usage: harden.sh [--approve-deletion USER ...]'
    shift
    approved=("$@")
fi

collect_deletion_candidates
prepare_audit
trap 'finish_audit "$?"' EXIT

require_deletion_approval
harden_system
harden_network
harden_ssh
harden_identity

verify_policy
(( audit_failed == 0 )) || exit 1

log 'Hardening framework completed'
