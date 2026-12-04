#!/bin/bash
set -e

user=${1:?Indique le nom du compte}
[[ "$user" =~ ^[a-z_][a-z0-9_-]*$ ]] || exit 1

temp=$(mktemp /etc/sudoers.d/.junior.XXXXXX)
trap 'rm -f -- "$temp"' EXIT

printf '%s ALL=(root) PASSWD: /usr/bin/systemctl restart apache2, NOEXEC: /usr/bin/journalctl ""\n' "$user" > "$temp"
chmod 440 "$temp"

visudo -c -f "$temp"
mv -- "$temp" /etc/sudoers.d/junior
