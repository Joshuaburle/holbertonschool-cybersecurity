#!/bin/bash

if (( EUID != 0 )); then
    printf '%s\n' 'Error: the network module requires root.' >&2
    exit 1
fi

harden_network() {
    local ports=("$SSH_PORT")

    if [[ $ALLOW_HTTP == yes ]]; then
        ports+=("$HTTP_PORT")
    fi

    if [[ $ALLOW_HTTPS == yes ]]; then
        ports+=("$HTTPS_PORT")
    fi

    if [[ ! -d /etc/hardening ]]; then
        install -d -m 0755 /etc/hardening
        log 'Created /etc/hardening'
    fi

    {
        printf '%s\n' DEFAULT_INPUT=deny DEFAULT_OUTPUT=allow
        printf 'ALLOW_TCP=%s\n' "${ports[@]}" | awk '!seen[$0]++'
    } > "$scratch/firewall.rules"

    save_config "$scratch/firewall.rules" /etc/hardening/firewall.rules

    {
        awk '
            !/^[[:space:]]*net[.]ipv4[.](ip_forward|icmp_echo_ignore_all)[[:space:]]*=/
        ' /etc/sysctl.conf

        printf '%s\n' \
            'net.ipv4.ip_forward = 0' \
            'net.ipv4.icmp_echo_ignore_all = 1'
    } > "$scratch/sysctl.conf"

    save_config "$scratch/sysctl.conf" /etc/sysctl.conf
    log 'Persistent network policy saved'
}
