#!/bin/bash
set -e

[[ "$1" == libpam-pwquality ]] || exit 1

if ! dpkg -s "$1" 2>/dev/null | grep -q '^Status: install ok installed$'; then
    apt-get install -y $1
fi

sed -i -e '1i password requisite pam_pwquality.so retry=3 minlen=12 minclass=3' \
       -e '/^[[:space:]]*password[[:space:]].*pam_pwquality\.so/d' "$2"
