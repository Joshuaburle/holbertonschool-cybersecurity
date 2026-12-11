#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: the SSH module requires root.' >&2
    exit 1
fi

harden_ssh() {
    local target=/etc/ssh/sshd_config expected
    [[ -f $target ]] || die "Missing $target"

    if [[ ! -d /run/sshd ]]; then
        install -d -m 0755 /run/sshd
        log 'Created /run/sshd for SSH validation'
    fi

    {
        printf 'Port %s\n' "$SSH_PORT"
        printf 'AllowUsers %s\n' "${ALLOWED_SSH_USERS[*]}"
        printf '%s\n' \
            'PasswordAuthentication no' \
            'PubkeyAuthentication yes' \
            'KbdInteractiveAuthentication no' \
            'AuthenticationMethods publickey' \
            'PermitRootLogin no'

        awk '
            {
                key = tolower($1)
                if (key == "match") in_match = 1
                if (!in_match && key ~ /^(port|allowusers|passwordauthentication|pubkeyauthentication|kbdinteractiveauthentication|challengeresponseauthentication|authenticationmethods|permitrootlogin)$/) next
                print
            }
        ' "$target"
    } > "$scratch/sshd_config"

    sshd -t -f "$scratch/sshd_config"
    sshd -T -f "$scratch/sshd_config" > "$scratch/sshd-effective"

    for expected in \
        'passwordauthentication no' \
        'pubkeyauthentication yes' \
        'kbdinteractiveauthentication no' \
        'authenticationmethods publickey' \
        'permitrootlogin no'; do
        grep -Fxq -- "$expected" "$scratch/sshd-effective" ||
            die "Unexpected SSH configuration: expected $expected"
    done

    [[ $(awk '$1 == "port" { print $2 }' "$scratch/sshd-effective") == "$SSH_PORT" ]] ||
        die 'The effective SSH listening ports differ from SSH_PORT'

    [[ $(awk '$1 == "allowusers" {
        for (i = 2; i <= NF; i++) print $i
    }' "$scratch/sshd-effective" | paste -sd ' ' -) == "${ALLOWED_SSH_USERS[*]}" ]] ||
        die 'The effective SSH allowlist differs from ALLOWED_SSH_USERS'

    save_config "$scratch/sshd_config" "$target"
    log 'SSH configuration validated and saved; daemon reload left to the operator'
}
