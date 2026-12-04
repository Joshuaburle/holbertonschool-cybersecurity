#!/bin/bash
set -e

config=$(realpath -e -- "${1:?Indique le chemin de sshd_config}")
temp=$(mktemp "${config}.XXXXXX")
trap 'rm -f -- "$temp"' EXIT

cp -p -- "$config" "$temp"

{
    echo 'PermitRootLogin no'
    echo 'PasswordAuthentication no'
    echo 'PubkeyAuthentication yes'
    cat -- "$config"
} > "$temp"

sed -i -E '4,${/^[[:space:]]*(PermitRootLogin|PasswordAuthentication|PubkeyAuthentication)([[:space:]=]|$)/Id;}' "$temp"

/usr/sbin/sshd -t -f "$temp"
mv -- "$temp" "$config"
service ssh reload
