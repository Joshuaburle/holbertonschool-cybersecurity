#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: the SSH module requires root.' >&2
    exit 1
fi

validate_ssh_config() {
    if [[ -z $SSH_PORT ]] && (( ${#ALLOWED_SSH_USERS[@]} == 0 )); then
        log 'SSH policy parameters are unset'
        return
    fi

    if [[ ! $SSH_PORT =~ ^[1-9][0-9]{0,4}$ ]] ||
        (( SSH_PORT > 65535 || ${#ALLOWED_SSH_USERS[@]} == 0 )); then
        printf '%s\n' 'Error: set a valid SSH_PORT and at least one ALLOWED_SSH_USERS entry.' >&2
        log 'Error: invalid SSH_PORT or missing ALLOWED_SSH_USERS'
        return 1
    fi

    log 'SSH policy parameters validated'
}
