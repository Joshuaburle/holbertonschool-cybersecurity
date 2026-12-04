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
    sed -E '/^[[:space:]]*(PermitRootLogin|PasswordAuthentication|PubkeyAuthentication)([[:space:]=]|$)/Id' "$config"
} > "$temp"

/usr/sbin/sshd -t -f "$temp"
mv -- "$temp" "$config"
service ssh reload
